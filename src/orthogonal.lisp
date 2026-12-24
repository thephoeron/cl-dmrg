;;;; src/orthogonal.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Decompositions as objects, and the QR and LQ decompositions.
;;;;
;;;; To decompose a tensor, some of its indices are taken together as the rows
;;;; of a matrix and the others as its columns.  The matrix is stored by
;;;; columns, since both algorithms work on whole columns, and scaled as
;;;; src/arithmetic.lisp says.

(in-package #:cl-dmrg/decompositions)

(defclass decomposition ()
  ((left-factor :initarg :left-factor :reader left-factor
                :documentation "The left factor, whose last index is the bond.")
   (right-factor :initarg :right-factor :reader right-factor
                 :documentation "The right factor, whose first index is the bond."))
  (:documentation "A tensor written as a product of two others over one new index, the bond.
An abstract class."))

(defclass orthogonal-triangular (decomposition)
  ()
  (:documentation "The result of QR: a left factor with orthonormal columns, and an upper
triangular right factor."))

(defclass triangular-orthogonal (decomposition)
  ()
  (:documentation "The result of LQ: a lower triangular left factor, and a right factor with
orthonormal rows."))

(defmethod print-object ((decomposition decomposition) stream)
  "Print DECOMPOSITION with the dimension of its bond."
  (print-unreadable-object (decomposition stream :type t)
    (format stream "bond ~D" (index-dimension (first (indices (right-factor decomposition)))))))

(defmethod recompose ((decomposition decomposition))
  "The contraction of the two factors over the bond."
  (let ((right (right-factor decomposition)))
    (contract (left-factor decomposition) right :over (list (index-name (first (indices right)))))))

;;; ------------------------------------------------------------------
;;; A tensor as a matrix, stored by columns

(defstruct (matrix (:constructor matrix (re im rows columns)) (:copier nil) (:predicate nil))
  "A matrix stored by columns: the entry in row I and column J is at I + J ROWS."
  (re nil :type parts :read-only t)
  (im nil :type (or null parts) :read-only t)
  (rows 1 :type (integer 1) :read-only t)
  (columns 1 :type (integer 1) :read-only t))

(defun zero-matrix (rows columns complex)
  "A matrix of zeros."
  (matrix (make-parts (* rows columns)) (when complex (make-parts (* rows columns))) rows columns))

(defun transposed (x rows columns)
  "The parts X of a ROWS x COLUMNS matrix stored by rows, stored by columns; or the
other way round, for a COLUMNS x ROWS matrix.  NIL for NIL."
  (gathered x (list rows columns) '(1 0) nil))

(defun negated (x)
  "The parts X negated, without making -0.0 of 0; NIL for NIL."
  (when x (map-into (make-parts (length x)) (lambda (y) (- 0d0 y)) x)))

(defun adjoint (matrix)
  "The conjugate transpose of MATRIX."
  (let ((rows (matrix-rows matrix)) (columns (matrix-columns matrix)))
    (matrix (transposed (matrix-re matrix) columns rows) (negated (transposed (matrix-im matrix) columns rows))
            columns rows)))

(defun sides (operator tensor left bond)
  "The indices of TENSOR named in LEFT, in that order, and the others.  Signals
ARGUMENT-ERROR from OPERATOR unless LEFT names indices of TENSOR and BOND is a name
that none of them has."
  (let ((indices (indices tensor)))
    (check-names operator 'left left indices)
    (when (find-index bond indices)
      (argument-fail operator 'bond bond (format nil "a name other than ~S" (names indices))))
    (values (mapcar (lambda (name) (find-index name indices)) left)
            (remove-if (lambda (index) (member (index-name index) left :test #'equal)) indices))))

(defun tensor-matrix (tensor left right)
  "TENSOR as a matrix whose rows are the indices LEFT and whose columns are the
indices RIGHT, multiplied by 2^-E so that its largest part is in [1/2, 1); and E."
  (multiple-value-bind (re im) (tensor-parts tensor)
    (let* ((indices (indices tensor)) (exponent (or (largest-exponent re im) 0))
           ;; By columns: the rows' indices vary fastest.
           (order (mapcar (lambda (index) (position index indices)) (append right left))))
      (flet ((part (x) (gathered x (dimensions indices) order exponent)))
        (values (matrix (part re) (part im) (reduce #'* (dimensions left)) (reduce #'* (dimensions right)))
                exponent)))))

(defun left-tensor (matrix left bond)
  "MATRIX as a tensor whose rows are the indices LEFT, and whose columns are BOND."
  (let ((rows (matrix-rows matrix)) (columns (matrix-columns matrix)))
    (dense-tensor-from (append left (list (make-index bond columns)))
                       (transposed (matrix-re matrix) columns rows) (transposed (matrix-im matrix) columns rows))))

(defun right-tensor (matrix bond right)
  "The adjoint of MATRIX as a tensor whose rows are BOND, and whose columns are the
indices RIGHT."
  ;; Stored by columns, a matrix is its transpose stored by rows.
  (dense-tensor-from (cons (make-index bond (matrix-columns matrix)) right)
                     (copy-seq (matrix-re matrix)) (negated (matrix-im matrix))))

(defun rescaled (operator matrix exponent)
  "MATRIX multiplied by 2^EXPONENT in place, or OUT-OF-RANGE from OPERATOR."
  (unless (rescale (matrix-re matrix) (matrix-im matrix) exponent) (range-fail operator))
  matrix)

;;; ------------------------------------------------------------------
;;; Householder reflections

(defun reflect (vr vi v yr yi y count factor)
  "Apply I - FACTOR v v* to a column of COUNT entries at Y, for the vector v at V."
  (multiple-value-bind (a b) (column-product vr vi v yr yi y count)
    ;; A coefficient below the floor would make products that underflow.
    (subtract-complex-multiple (floored (* a factor)) (floored (* b factor)) vr vi v yr yi y count)))

(defstruct (reflections (:constructor reflections (vectors factors diagonal-re diagonal-im order))
                        (:copier nil) (:predicate nil))
  "What HOUSEHOLDER finds: A P = Q R, with Q a product of reflections."
  ;; Below and on the diagonal, the reflections' vectors; above it, R.
  (vectors nil :type matrix :read-only t)
  ;; What multiplies v v* in each reflection, or zero for none.
  (factors nil :type parts :read-only t)
  (diagonal-re nil :type parts :read-only t)
  (diagonal-im nil :type parts :read-only t)
  ;; The column of A that became each column of A P.
  (order nil :type vector :read-only t))

(defun householder (matrix &key pivot)
  "Factor MATRIX, which is overwritten, by Householder reflections.  With PIVOT,
each step takes the longest column left; without it, P is the identity."
  (let* ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)) (n (matrix-columns matrix))
         (k (min m n)) (factors (make-parts k)) (dr (make-parts k)) (di (make-parts k))
         (order (make-array n)) (norms (make-parts n)) (reference (make-parts n)))
    (dotimes (j n)
      (setf (aref order j) j
            (aref norms j) (squared-norm re im (* j m) m)
            (aref reference j) (aref norms j)))
    (dotimes (step k (reflections matrix factors dr di order))
      (when pivot
        (let ((longest step))
          (loop for j from (1+ step) below n do (when (> (aref norms j) (aref norms longest)) (setf longest j)))
          (unless (= longest step)
            (dolist (x (list order norms reference)) (rotatef (aref x step) (aref x longest)))
            (dolist (x (list re im)) (swap-columns x (* step m) (* longest m) m)))))
      (let* ((at (+ step (* step m))) (count (- m step)) (norm (sqrt (squared-norm re im at count))))
        (unless (zerop norm)
          ;; Send the column x to -p |x| e, with p the phase of its first entry.
          ;; That sign makes v = x + p |x| e free of cancellation.
          (let* ((a (aref re at)) (b (if im (aref im at) 0d0)) (size (modulus a b))
                 (cosine (if (zerop size) 1d0 (floored (/ a size)))) (sine (if (zerop size) 0d0 (floored (/ b size)))))
            (setf (aref dr step) (- (* cosine norm)) (aref di step) (- (* sine norm))
                  (aref re at) (* cosine (+ size norm))
                  (aref factors step) (/ (* norm (+ norm size))))
            (when im (setf (aref im at) (* sine (+ size norm))))
            (loop
              for j from (1+ step) below n
              for to = (+ step (* j m))
              do (reflect re im at re im to count (aref factors step))
                 (when pivot
                   ;; What is left of the column, unless too many digits are gone.
                   (let* ((top (modulus (aref re to) (if im (aref im to) 0d0))) (left (- (aref norms j) (* top top))))
                     (setf (aref norms j)
                           (if (> left (* 1d-3 (aref reference j)))
                               left
                               (setf (aref reference j) (squared-norm re im (1+ to) (1- count))))))))))))))

(defun apply-reflections (reflections matrix)
  "Multiply MATRIX by Q from the left, in place."
  (let* ((vectors (reflections-vectors reflections)) (factors (reflections-factors reflections))
         (vr (matrix-re vectors)) (vi (matrix-im vectors)) (m (matrix-rows vectors)))
    (dotimes (j (matrix-columns matrix) matrix)
      (loop for step from (1- (length factors)) downto 0
            do (unless (zerop (aref factors step))
                 (reflect vr vi (+ step (* step m)) (matrix-re matrix) (matrix-im matrix) (+ step (* j m))
                          (- m step) (aref factors step)))))))

(defun unit-triangle (reflections)
  "The factors Q and R*, of K columns each, with the diagonal of R made real and not
negative.  R* rather than R, since it is stored by columns."
  (let* ((vectors (reflections-vectors reflections)) (re (matrix-re vectors)) (im (matrix-im vectors))
         (m (matrix-rows vectors)) (n (matrix-columns vectors)) (k (min m n))
         (q (zero-matrix m k im)) (r (zero-matrix n k im)))
    (dotimes (j k)
      (let* ((a (aref (reflections-diagonal-re reflections) j)) (b (aref (reflections-diagonal-im reflections) j))
             (size (modulus a b))
             (cosine (if (zerop size) 1d0 (floored (/ a size)))) (sine (if (zerop size) 0d0 (floored (/ b size)))))
        ;; Q D and D* R, for the diagonal matrix D of the phases of R's diagonal.
        (setf (aref (matrix-re q) (+ j (* j m))) cosine)
        (when im (setf (aref (matrix-im q) (+ j (* j m))) sine))
        (setf (aref (matrix-re r) (+ j (* j n))) size)
        (loop for i from (1+ j) below n
              for from = (+ j (* i m)) for to = (+ i (* j n))
              for c = (aref re from) for d = (if im (aref im from) 0d0)
              do (setf (aref (matrix-re r) to) (+ (* cosine c) (* sine d)))
                 (when im (setf (aref (matrix-im r) to) (- (* sine c) (* cosine d)))))))
    (values (apply-reflections reflections q) r)))

;;; ------------------------------------------------------------------
;;; QR and LQ

(defmethod qr ((tensor dense-tensor) left &key (bond :bond))
  "An ORTHOGONAL-TRIANGULAR decomposition, by Householder reflections."
  (multiple-value-bind (left right) (sides 'qr tensor left bond)
    (multiple-value-bind (matrix exponent) (tensor-matrix tensor left right)
      (multiple-value-bind (q r) (unit-triangle (householder matrix))
        (make-instance 'orthogonal-triangular
                       :left-factor (left-tensor q left bond)
                       :right-factor (right-tensor (rescaled 'qr r exponent) bond right))))))

(defmethod lq ((tensor dense-tensor) left &key (bond :bond))
  "A TRIANGULAR-ORTHOGONAL decomposition, from the QR decomposition of the adjoint."
  (multiple-value-bind (left right) (sides 'lq tensor left bond)
    (multiple-value-bind (matrix exponent) (tensor-matrix tensor left right)
      ;; A* = Q R, so A = R* Q*.
      (multiple-value-bind (q r) (unit-triangle (householder (adjoint matrix)))
        (make-instance 'triangular-orthogonal
                       :left-factor (left-tensor (rescaled 'lq r exponent) left bond)
                       :right-factor (right-tensor q bond right))))))
