;;;; src/singular-values.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The singular value decomposition, by one-sided Jacobi rotations, and its
;;;; truncation.
;;;;
;;;; For a matrix A with no more columns than rows:
;;;;
;;;;   1. A P = Q R, by Householder reflections with column pivoting;
;;;;   2. plane rotations make the columns of R* orthogonal: R* W = V S;
;;;;   3. so A = (Q W) S (P V)*, and the norms S of the columns are the singular
;;;;      values.
;;;;
;;;; A wider matrix is decomposed as its adjoint.  Q W is orthonormal whatever
;;;; the rank of A.  A column of V whose singular value is zero is made up
;;;; afterwards.
;;;;
;;;; The rotations take the pairs of columns row by row in a fixed order, with
;;;; angles up to a quarter turn, as G. E. Forsythe and P. Henrici's theorem on
;;;; cyclic Jacobi methods asks (Trans. Amer. Math. Soc. 94, 1960).  It says that
;;;; the method converges in exact arithmetic; nothing says so for rounded
;;;; numbers, so there is a limit to the sweeps.  notes/m1-measurements.md has
;;;; what was measured.

(in-package #:cl-dmrg/decompositions)

(defconstant +shortest-squared+ (scale-float 1d0 -680)
  "A column whose squared norm is below this, a norm of 2^-340, counts as zero.
Arithmetic that drops parts below 2^-400 can't make so short a column
orthogonal to the others.")

;;; ------------------------------------------------------------------
;;; Rotations

(defun refresh-norms (matrix norms)
  "Put the squared norms of MATRIX's columns in NORMS, and clear a column that is
too short."
  (let ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)))
    (dotimes (j (matrix-columns matrix) norms)
      (let ((norm (squared-norm re im (* j m) m)))
        (when (< norm +shortest-squared+)
          (setf norm 0d0)
          (dolist (x (list re im)) (when x (fill x 0d0 :start (* j m) :end (* (1+ j) m)))))
        (setf (aref norms j) norm)))))

(defun rotate-pair (matrix p q c s cosine sine)
  "Multiply column Q of MATRIX by COSINE - i SINE, and turn columns P and Q by the
angle with cosine C and sine S."
  (let* ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)) (p (* p m)) (q (* q m)))
    (when im
      (turn-phase re im q m cosine sine)
      (rotate im p q m c s))
    (rotate re p q m c s)))

(defun orthogonalize-pair (matrix turns norms p q tolerance)
  "Make columns P and Q of MATRIX orthogonal, by a rotation that TURNS gets too,
unless the cosine of their angle is at most TOLERANCE.  Returns the cosine, or
zero in that case."
  (let ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)))
    (multiple-value-bind (a b) (column-product re im (* p m) re im (* q m) m)
      (let* ((size (modulus a b)) (norm-p (aref norms p)) (norm-q (aref norms q)) (both (* (sqrt norm-p) (sqrt norm-q))))
        (if (<= size (* tolerance both))
            0d0
            (let* (;; A phase makes a complex product positive; a real one keeps its sign.
                   (product (if im size a))
                   (zeta (/ (- norm-q norm-p) (* 2 product)))
                   ;; The tangent of the smaller angle.  It may be far below 2^-400
                   ;; and must not be set to zero, or the pair would never turn.
                   (tangent (/ (if (minusp zeta) -1d0 1d0) (+ (abs zeta) (sqrt (+ 1 (* zeta zeta))))))
                   (c (/ (sqrt (+ 1 (* tangent tangent))))) (s (* c tangent))
                   (cosine (floored (/ a size))) (sine (floored (/ b size))))
              (rotate-pair matrix p q c s cosine sine)
              (rotate-pair turns p q c s cosine sine)
              (flet ((update (j change)
                       (let* ((old (aref norms j)) (new (+ old change)))
                         ;; A norm that falls a lot has lost its digits.
                         (setf (aref norms j) (if (> new (* 0.01d0 old)) new (squared-norm re im (* j m) m))))))
                (update p (- (* tangent product)))
                (update q (* tangent product)))
              (/ size both)))))))

(defun orthogonalize (matrix maximum-sweeps)
  "Make the columns of MATRIX orthogonal, in place.  Returns the unitary matrix it
was multiplied by; the number of sweeps, or NIL when MAXIMUM-SWEEPS weren't
enough; and the largest cosine met in the last sweep."
  (let* ((n (matrix-columns matrix)) (turns (zero-matrix n n (matrix-im matrix))) (norms (make-parts n))
         ;; An inner product of rounded numbers can stay a few units from zero
         ;; however often it is rotated; the 4 allows for that when N is small.
         (tolerance (* (+ 4 (sqrt (coerce (matrix-rows matrix) 'double-float))) +unit+)) (cosine 0d0))
    (dotimes (j n) (setf (aref (matrix-re turns) (+ j (* j n))) 1d0))
    (loop for sweep from 1 to maximum-sweeps
          do (setf cosine 0d0)
             (refresh-norms matrix norms)
             (dotimes (p (1- n))
               (loop for q from (1+ p) below n
                     do (setf cosine (max cosine (orthogonalize-pair matrix turns norms p q tolerance)))))
             (when (zerop cosine) (return-from orthogonalize (values turns sweep 0d0))))
    (values turns nil cosine)))

;;; ------------------------------------------------------------------
;;; From orthogonal columns to orthonormal ones

(defun fill-column (matrix j columns)
  "Make column J of MATRIX a unit vector orthogonal to those in the list COLUMNS,
which are orthonormal and fewer than the rows."
  (let* ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)) (at (* j m))
         (axis 0) (least 2d0))
    ;; Start from the axis that lies least in their span.
    (dotimes (i m)
      (let ((inside (loop for k in columns for place = (+ i (* k m))
                          sum (let ((size (modulus (aref re place) (if im (aref im place) 0d0))))
                                (if (< size 1d-100) 0d0 (* size size))))))
        (when (< inside least) (setf axis i least inside))))
    (setf (aref re (+ at axis)) 1d0)
    ;; Take away its part in the span; twice, since once can leave some.
    (loop repeat 2
          do (dolist (k columns) (reflect re im (* k m) re im at m 1d0)))
    (let ((norm (sqrt (squared-norm re im at m))))
      (divide-column re at m norm)
      (divide-column im at m norm))))

(defun normalize-columns (matrix)
  "Divide the orthogonal columns of MATRIX by their norms, in place, and put unit
vectors orthogonal to the rest where they are zero.  Returns the norms."
  (let* ((re (matrix-re matrix)) (im (matrix-im matrix)) (m (matrix-rows matrix)) (n (matrix-columns matrix))
         (norms (refresh-norms matrix (make-parts n))) (done '()))
    (map-into norms #'sqrt norms)
    (dotimes (j n)
      (unless (zerop (aref norms j))
        (divide-column re (* j m) m (aref norms j))
        (divide-column im (* j m) m (aref norms j))
        (push j done)))
    (dotimes (j n norms)
      (when (zerop (aref norms j))
        (fill-column matrix j done)
        (push j done)))))

(defun triangle (reflections)
  "R*, a square matrix, from the REFLECTIONS of a matrix with no more columns than
rows."
  (let* ((vectors (reflections-vectors reflections)) (re (matrix-re vectors)) (im (matrix-im vectors))
         (m (matrix-rows vectors)) (n (matrix-columns vectors)) (l (zero-matrix n n im)))
    (dotimes (j n l)
      (setf (aref (matrix-re l) (+ j (* j n))) (floored (aref (reflections-diagonal-re reflections) j)))
      (when im (setf (aref (matrix-im l) (+ j (* j n))) (floored (- (aref (reflections-diagonal-im reflections) j)))))
      (loop for i from (1+ j) below n
            do (setf (aref (matrix-re l) (+ i (* j n))) (aref re (+ j (* i m))))
               (when im (setf (aref (matrix-im l) (+ i (* j n))) (- (aref im (+ j (* i m))))))))))

(defun arranged (matrix rows columns count)
  "The matrix of COUNT rows whose entry I, J is MATRIX's in the column (AREF COLUMNS J),
and its row R with I = (AREF ROWS R).  Rows that ROWS doesn't name are zero."
  (let* ((m (matrix-rows matrix)) (n (length columns)) (result (zero-matrix count n (matrix-im matrix))))
    (loop for from in (list (matrix-re matrix) (matrix-im matrix))
          for to in (list (matrix-re result) (matrix-im result))
          do (when from
               (dotimes (j n)
                 (dotimes (i m)
                   (setf (aref to (+ (aref rows i) (* j count))) (aref from (+ i (* (aref columns j) m))))))))
    result))

(defun counting (n)
  "The vector of the integers from 0 below N."
  (let ((v (make-array n))) (dotimes (i n v) (setf (aref v i) i))))

(defun decompose (matrix maximum-sweeps)
  "U, the singular values, V, and the last two values of ORTHOGONALIZE, for a MATRIX
with no more columns than rows, which is overwritten.  The values come largest
first."
  (let* ((m (matrix-rows matrix)) (n (matrix-columns matrix)) (reflections (householder matrix :pivot t))
         (triangle (triangle reflections)))
    (multiple-value-bind (turns sweeps cosine) (orthogonalize triangle maximum-sweeps)
      (let* ((norms (normalize-columns triangle))
             (order (stable-sort (counting n) #'> :key (lambda (j) (aref norms j)))))
        (values (apply-reflections reflections (arranged turns (counting n) order m))
                (map-into (make-parts n) (lambda (j) (aref norms j)) order)
                (arranged triangle (reflections-order reflections) order n)
                sweeps cosine)))))

;;; ------------------------------------------------------------------
;;; Truncation

(defclass singular-value-decomposition (decomposition)
  ((values :initarg :values :documentation "The singular values kept, a vector, largest first.")
   (dropped :initarg :dropped :initform 0d0 :reader discarded-norm
            :documentation "The norm of the singular values dropped.")
   (whole :initarg :whole :documentation "The norm of all the singular values.")
   (sweeps :initarg :sweeps :reader svd-sweeps
           :documentation "How many sweeps of rotations it took, or NIL when they weren't enough and
the restart ACCEPT-FACTORS was chosen.")
   (split-tie-p :initarg :split-tie-p :initform nil :reader svd-split-tie-p
                :documentation "True when truncation parted two singular values that are tied: that
differ by at most the fraction TIE-TOLERANCE, or 1e-10 when it wasn't given.
Values below about 1e-6 of the largest can be tied without this showing it,
since rounding alone moves them by more."))
  (:documentation "The result of SVD: a left factor with orthonormal columns, a right factor with
orthonormal rows, the singular values between them, and what was dropped."))

(defmethod singular-values ((decomposition singular-value-decomposition))
  "A copy of the values kept."
  (copy-seq (slot-value decomposition 'values)))

(defmethod discarded-weight ((decomposition singular-value-decomposition))
  "The square of DISCARDED-NORM over the norm of all the values."
  (with-slots (dropped whole) decomposition
    (if (zerop dropped)
        0d0
        (let ((ratio (/ dropped whole))) (if (< ratio 1d-150) 0d0 (* ratio ratio))))))

(defmethod recompose ((decomposition singular-value-decomposition))
  "The left factor, times the singular values, times the right factor."
  (with-slots (left-factor right-factor values) decomposition
    (let ((bond (index-name (first (indices right-factor)))))
      (contract left-factor (scaled-rows right-factor values) :over (list bond)))))

(defun scaled-rows (tensor values)
  "TENSOR with the entries at each value of its first index multiplied by the one
of VALUES there."
  (let* ((indices (indices tensor)) (dimensions (dimensions indices)) (count (length values))
         (exponent (or (largest-exponent values nil) 0)) (factors (gathered values (list count) '(0) exponent)))
    (multiple-value-bind (re im) (tensor-parts tensor)
      (let ((run (/ (length re) count)) (order (counting (length dimensions))))
        (flet ((scaled (x)
                 ;; No exponent to take out: the entries of a unitary matrix are at most 1.
                 (let ((y (gathered x dimensions (coerce order 'list) 0)))
                   (when y
                     (dotimes (i (length y) y)
                       (setf (aref y i) (* (aref factors (floor i run)) (aref y i))))))))
          (let ((re (scaled re)) (im (scaled im)))
            (unless (rescale re im exponent) (range-fail 'recompose))
            (dense-tensor-from indices re im)))))))

(defun check-limits (operator maximum-bond maximum-discarded-weight tie-tolerance)
  "Signal ARGUMENT-ERROR from OPERATOR unless each limit is NIL or in its range."
  (flet ((check (name value type expected)
           (unless (or (null value) (typep value type)) (argument-fail operator name value expected))))
    (check 'maximum-bond maximum-bond '(integer 1) "a positive integer, or NIL")
    (check 'maximum-discarded-weight maximum-discarded-weight '(real 0 (1)) "a real from 0 up to but not 1, or NIL")
    (check 'tie-tolerance tie-tolerance '(real 0) "a real that is not negative, or NIL")))

(defun tied-p (larger smaller tolerance)
  "True when the values LARGER and SMALLER, not both zero, differ by at most the
fraction TOLERANCE of the smaller."
  (and (plusp smaller) (<= (- larger smaller) (* tolerance smaller))))

(defun kept-count (values dropped maximum-bond maximum-discarded-weight tie-tolerance)
  "How many of VALUES to keep, a vector with the largest first, and whether that
parts a tie.  DROPPED is the norm of values dropped before.  VALUES and DROPPED are
scaled, so that no square underflows that matters."
  (flet ((square (x) (if (< x 1d-150) 0d0 (* x x))))
    (let* ((count (length values)) (keep count)
           (before (square dropped))
           (whole (+ before (loop for i from (1- count) downto 0 sum (square (aref values i))))))
      (when maximum-discarded-weight
        (loop with limit = (* (coerce maximum-discarded-weight 'double-float) whole)
              with weight = before
              while (> keep 1)
              do (incf weight (square (aref values (1- keep))))
                 (if (<= weight limit) (decf keep) (return))))
      (when maximum-bond (setf keep (min keep maximum-bond)))
      (flet ((parts-tie-p (keep tolerance)
               (and (< keep count) (tied-p (aref values (1- keep)) (aref values keep) tolerance))))
        (when tie-tolerance
          (let ((fewer (loop for i from keep downto 1 unless (parts-tie-p i tie-tolerance) return i)))
            (when fewer (setf keep fewer))))
        (values keep (parts-tie-p keep (or tie-tolerance 1d-10)))))))

(defun norm-of (values &optional (before 0d0))
  "The norm of the vector VALUES together with the number BEFORE.  The vector is
scaled, so its largest value is near 1 unless all are zero."
  (sqrt (loop with sum = (if (< before 1d-150) 0d0 (* before before))
              for i from (1- (length values)) downto 0
              for x = (aref values i)
              do (unless (< x 1d-150) (incf sum (* x x)))
              finally (return sum))))

(defun first-columns (x size)
  "The first SIZE parts of X, or NIL for NIL."
  (when x (subseq x 0 size)))

(defmethod truncate-decomposition ((decomposition singular-value-decomposition)
                                   &key maximum-bond maximum-discarded-weight tie-tolerance)
  "The weight counts what earlier truncations dropped too."
  (check-limits 'truncate-decomposition maximum-bond maximum-discarded-weight tie-tolerance)
  (with-slots (left-factor right-factor values dropped whole sweeps split-tie-p) decomposition
    (let* ((right (indices right-factor)) (bond (index-name (first right))) (left (butlast (indices left-factor)))
           (exponent (if (zerop whole) 0 (nth-value 1 (decode-float whole)))))
      ;; The matrices as DECOMPOSE gives them, from the tensors.
      (flet ((columns (tensor indices)
               (multiple-value-bind (re im) (tensor-parts tensor)
                 (let ((order (mapcar (lambda (index) (position index (indices tensor))) indices))
                       (dimensions (dimensions (indices tensor))))
                   (matrix (gathered re dimensions order nil) (gathered im dimensions order nil)
                           (reduce #'* (dimensions (rest indices))) (index-dimension (first indices)))))))
        (let ((v (columns right-factor right)))
          (truncated (columns left-factor (cons (first (last (indices left-factor))) left))
                     (gathered values (list (length values)) '(0) exponent)
                     (matrix (matrix-re v) (negated (matrix-im v)) (matrix-rows v) (matrix-columns v))
                     left bond (rest right) exponent sweeps
                     (or (scaled-back dropped (- exponent)) 0d0) split-tie-p
                     maximum-bond maximum-discarded-weight tie-tolerance 'truncate-decomposition))))))

(defun truncated (u values v left bond right exponent sweeps dropped split-tie-p
                  maximum-bond maximum-discarded-weight tie-tolerance operator)
  "The SINGULAR-VALUE-DECOMPOSITION with the factors U and V* and the scaled VALUES
between them, less what the limits drop.  VALUES and DROPPED, the norm of values
dropped before, are to be multiplied by 2^EXPONENT.  SPLIT-TIE-P stays as it was
when nothing is dropped now."
  (multiple-value-bind (keep splits-p) (kept-count values dropped maximum-bond maximum-discarded-weight tie-tolerance)
    (let ((kept (subseq values 0 keep)) (lost (norm-of (subseq values keep) dropped)))
      (flet ((cut (matrix)
               (let ((size (* keep (matrix-rows matrix))))
                 (matrix (first-columns (matrix-re matrix) size) (first-columns (matrix-im matrix) size)
                         (matrix-rows matrix) keep)))
             (back (x) (or (scaled-back x exponent) (range-fail operator))))
        (let ((whole (back (norm-of values dropped))))
          (make-instance 'singular-value-decomposition
                         :left-factor (left-tensor (cut u) left bond)
                         :right-factor (right-tensor (cut v) bond right)
                         :values (map-into (make-parts keep) #'back kept)
                         :dropped (back lost) :whole whole :sweeps sweeps
                         :split-tie-p (if (= keep (length values)) split-tie-p splits-p)))))))

;;; ------------------------------------------------------------------
;;; The operation

(defmethod svd ((tensor dense-tensor) left
                &key (bond :bond) maximum-bond maximum-discarded-weight tie-tolerance (maximum-sweeps 30))
  "A SINGULAR-VALUE-DECOMPOSITION, by one-sided Jacobi rotations."
  (check-limits 'svd maximum-bond maximum-discarded-weight tie-tolerance)
  (unless (typep maximum-sweeps '(integer 1))
    (argument-fail 'svd 'maximum-sweeps maximum-sweeps "a positive integer"))
  (multiple-value-bind (left right) (sides 'svd tensor left bond)
    (multiple-value-bind (matrix exponent) (tensor-matrix tensor left right)
      (let ((wide (< (matrix-rows matrix) (matrix-columns matrix))))
        (multiple-value-bind (u values v sweeps cosine) (decompose (if wide (adjoint matrix) matrix) maximum-sweeps)
          (unless sweeps
            (restart-case (error 'no-convergence :operator 'svd :sweeps maximum-sweeps :cosine cosine)
              (accept-factors ()
                :report "Use the factors as they are."
                nil)))
          ;; When A* = U S V*, A = V S U*.
          (when wide (rotatef u v))
          (truncated u values v left bond right exponent sweeps 0d0 nil
                     maximum-bond maximum-discarded-weight tie-tolerance 'svd))))))
