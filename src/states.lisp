;;;; src/states.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Matrix product states of finite chains.
;;;;
;;;; A state has a tensor for each site.  The one at site K has the indices
;;;; (:BOND K), (:SITE K) and (:BOND K+1), so neighbours share the bond between
;;;; them, and CONTRACT sums over it and nothing else.
;;;;
;;;; Every state is in canonical form.  The tensors to the left of its
;;;; orthogonality centre have orthonormal columns and those to the right
;;;; orthonormal rows, so the tensor at the centre has the norm of the whole, and
;;;; what is dropped from it is what the state loses.
;;;;
;;;; A state never changes.  States may share tensors with one another, so none of
;;;; these is handed out without copying it.

(in-package #:cl-dmrg/states)

(defclass matrix-product-state ()
  ((tensors :initarg :tensors :documentation "The tensors, a simple vector with one for each site.")
   (centre :initarg :centre :reader orthogonality-centre :documentation "The site of the orthogonality centre."))
  (:documentation "A vector in the product of the spaces of a chain of sites, kept as one tensor
for each site.  It may have any norm, 0 included."))

(defun matrix-product-state-p (object)
  "True when OBJECT is a matrix product state."
  (typep object 'matrix-product-state))

(defmethod print-object ((state matrix-product-state) stream)
  "Print STATE with the number of its sites, its largest bond and its centre."
  (print-unreadable-object (state stream :type t)
    (format stream "~D site~:P, bond ~D, centre ~D" (site-count state) (reduce #'max (bond-dimensions state) :initial-value 1)
            (orthogonality-centre state))))

;;; ------------------------------------------------------------------
;;; Names and sizes

(defun bond-name (k)
  "The name of the bond to the left of site K."
  (list :bond k))

(defun site-name (k)
  "The name of the index of site K."
  (list :site k))

(defun tensors (state)
  "The tensors of STATE, which are not to be changed."
  (slot-value state 'tensors))

(defun dimension-of (tensor position)
  "The dimension of the index of TENSOR at POSITION."
  (index-dimension (nth position (indices tensor))))

(defun check-site (operator site state)
  "Signal ARGUMENT-ERROR from OPERATOR unless SITE is a site of STATE."
  (unless (and (integerp site) (< -1 site (site-count state)))
    (argument-fail operator 'site site (format nil "an integer from 0 up to ~D, the last site" (1- (site-count state))))))

(defun check-cut (operator cut state)
  "Signal ARGUMENT-ERROR from OPERATOR unless CUT is a cut of STATE."
  (unless (and (integerp cut) (< 0 cut (site-count state)))
    (argument-fail operator 'cut cut (format nil "an integer above 0 and below ~D, the number of sites" (site-count state)))))

(defmethod site-count ((state matrix-product-state))
  "How many tensors there are."
  (length (tensors state)))

(defmethod site-dimensions ((state matrix-product-state))
  "From the tensors' second indices."
  (map 'list (lambda (tensor) (dimension-of tensor 1)) (tensors state)))

(defmethod bond-dimensions ((state matrix-product-state))
  "From the first indices of all tensors but the first."
  (rest (map 'list (lambda (tensor) (dimension-of tensor 0)) (tensors state))))

(defmethod site-tensor ((state matrix-product-state) site)
  "A change to the copy doesn't change STATE."
  (check-site 'site-tensor site state)
  ;; Renaming nothing copies the entries.
  (rename-indices (aref (tensors state) site)))

;;; ------------------------------------------------------------------
;;; Tensors with a power of two taken out, so that products along a chain stay
;;; in range

(defun without-exponent (tensor)
  "TENSOR multiplied by 2^-E, so that its largest part is in [1/2, 1), or as it is
when it is zero; and E."
  (let ((exponent (exponent-of tensor)) (indices (indices tensor)))
    (multiple-value-bind (re im) (rearranged tensor (names indices) indices exponent)
      (values (dense-tensor-from indices re im) exponent))))

(defun with-exponent (operator tensor exponent)
  "TENSOR multiplied by 2^EXPONENT, or OUT-OF-RANGE from OPERATOR."
  (multiple-value-bind (re im) (tensor-parts tensor)
    (result-tensor operator (indices tensor) (copy-seq re) (when im (copy-seq im)) exponent)))

(defun check-norm (operator tensor)
  "Signal OUT-OF-RANGE from OPERATOR unless the norm of TENSOR fits in a double-float.
Then nothing that moving the centre makes of it is too large either."
  (multiple-value-bind (scaled exponent) (without-exponent tensor)
    (unless (scaled-back (norm scaled) exponent) (range-fail operator))))

(defun unit-tensor (operator state)
  "The tensor at the centre of STATE, divided by its norm.  Signals ARGUMENT-ERROR
from OPERATOR when that is 0."
  (let ((scaled (without-exponent (aref (tensors state) (orthogonality-centre state)))))
    (when (zerop (norm scaled))
      (argument-fail operator 'state state "a state whose norm is not 0"))
    ;; The scaled norm is at least 1/2, so neither it nor its inverse is far from 1.
    (scale scaled (/ (norm scaled)))))

(defun with-centre-tensor (state tensor)
  "STATE with TENSOR in place of the one at its centre."
  (let ((tensors (copy-seq (tensors state))) (centre (orthogonality-centre state)))
    (setf (aref tensors centre) tensor)
    (make-instance 'matrix-product-state :tensors tensors :centre centre)))

;;; ------------------------------------------------------------------
;;; Moving the centre

(defun step-left (operator tensors k limits)
  "Make the tensor at site K of the vector TENSORS orthonormal, and multiply what is
left of it into the one before.  LIMITS, unless it is NIL, is a list of arguments
for SVD.  Returns the weight dropped, and whether a tie was parted."
  (let ((tensor (aref tensors k)) (bond (bond-name k)))
    (multiple-value-bind (orthonormal rest weight tie-p)
        (if limits
            (let ((factors (apply #'svd tensor (list bond) :bond :carry limits)))
              (values (right-factor factors)
                      (scaled-rows (permute-indices (left-factor factors) (list :carry bond)) (singular-values factors) operator)
                      (discarded-weight factors) (svd-split-tie-p factors)))
            (let ((factors (lq tensor (list bond) :bond :carry)))
              (values (right-factor factors) (left-factor factors) 0d0 nil)))
      (setf (aref tensors k) (rename-indices orthonormal :carry bond)
            (aref tensors (1- k)) (rename-indices (contract (aref tensors (1- k)) rest) :carry bond))
      (values weight tie-p))))

(defun step-right (operator tensors k limits)
  "What STEP-LEFT does, with the tensor after site K in place of the one before."
  (let ((tensor (aref tensors k)) (left (list (bond-name k) (site-name k))) (bond (bond-name (1+ k))))
    (multiple-value-bind (orthonormal rest weight tie-p)
        (if limits
            (let ((factors (apply #'svd tensor left :bond :carry limits)))
              (values (left-factor factors) (scaled-rows (right-factor factors) (singular-values factors) operator)
                      (discarded-weight factors) (svd-split-tie-p factors)))
            (let ((factors (qr tensor left :bond :carry)))
              (values (left-factor factors) (right-factor factors) 0d0 nil)))
      (setf (aref tensors k) (rename-indices orthonormal :carry bond)
            (aref tensors (1+ k)) (rename-indices (contract rest (aref tensors (1+ k))) :carry bond))
      (values weight tie-p))))

(defun sweep (operator state site limits)
  "STATE with its centre at SITE, the share of its squared norm that LIMITS made it
lose on the way, and whether a tie was parted."
  (let ((tensors (copy-seq (tensors state))) (centre (orthogonality-centre state)) (lost 0d0) (tie-p nil))
    (flet ((note (weight parted-p)
             ;; Each cut drops a share of what the ones before it left.
             (incf lost (* (- 1 lost) weight))
             (when parted-p (setf tie-p t))))
      (loop for k from centre below site
            do (multiple-value-call #'note (step-right operator tensors k limits)))
      (loop for k from centre above site
            do (multiple-value-call #'note (step-left operator tensors k limits))))
    (values (make-instance 'matrix-product-state :tensors tensors :centre site) lost tie-p)))

(defun limits-list (operator maximum-bond maximum-discarded-weight tie-tolerance)
  "The limits as arguments for SVD, or NIL when all are NIL.  Signals ARGUMENT-ERROR
from OPERATOR when one is out of its range."
  (check-limits operator maximum-bond maximum-discarded-weight tie-tolerance)
  (when (or maximum-bond maximum-discarded-weight tie-tolerance)
    (list :maximum-bond maximum-bond :maximum-discarded-weight maximum-discarded-weight :tie-tolerance tie-tolerance)))

(defun with-unit-norm (operator state)
  "STATE divided by its norm, or ARGUMENT-ERROR from OPERATOR when that is 0."
  (with-centre-tensor state (unit-tensor operator state)))

(defmethod move-centre ((state matrix-product-state) site
                        &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  "By QR and LQ decompositions, or with a limit by singular value decompositions."
  (check-site 'move-centre site state)
  (multiple-value-bind (moved lost tie-p)
      (sweep 'move-centre state site (limits-list 'move-centre maximum-bond maximum-discarded-weight tie-tolerance))
    (values (if normalize (with-unit-norm 'move-centre moved) moved) lost tie-p)))

(defmethod truncate-bonds ((state matrix-product-state) &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  "The centre goes to the last site without truncation, and comes back with it."
  (let ((limits (limits-list 'truncate-bonds maximum-bond maximum-discarded-weight tie-tolerance)))
    (multiple-value-bind (truncated lost tie-p)
        (sweep 'truncate-bonds (sweep 'truncate-bonds state (1- (site-count state)) nil) 0 limits)
      (values (if normalize (with-unit-norm 'truncate-bonds truncated) truncated) lost tie-p))))

(defmethod normalize ((state matrix-product-state))
  "Only the tensor at the centre changes."
  (with-unit-norm 'normalize state))

(defmethod norm ((state matrix-product-state))
  "The norm of the tensor at the centre."
  (norm (aref (tensors state) (orthogonality-centre state))))

(defmethod scale ((state matrix-product-state) factor)
  "Only the tensor at the centre changes."
  (let ((tensor (scale (aref (tensors state) (orthogonality-centre state)) factor)))
    (check-norm 'scale tensor)
    (with-centre-tensor state tensor)))

(defmethod conjugate-entries ((state matrix-product-state))
  "Every tensor is conjugated."
  (make-instance 'matrix-product-state :tensors (map 'simple-vector #'conjugate-entries (tensors state))
                                       :centre (orthogonality-centre state)))

;;; ------------------------------------------------------------------
;;; Making states

(defun canonical-state (operator tensors)
  "The state with the vector TENSORS, which have the names of their places and may
be of any size, with its centre at site 0."
  ;; The tensors are scaled one by one, since the product of some of them may be
  ;; far out of range when the whole is not.
  (let ((exponent 0) (tensors (copy-seq tensors)))
    (flet ((take-exponent (k)
             (multiple-value-bind (tensor e) (without-exponent (aref tensors k))
               (setf (aref tensors k) tensor)
               (incf exponent e))))
      (dotimes (k (length tensors)) (take-exponent k))
      (loop for k from (1- (length tensors)) above 0
            do (step-left operator tensors k nil)
               (take-exponent (1- k))))
    (setf (aref tensors 0) (with-exponent operator (aref tensors 0) exponent))
    (check-norm operator (aref tensors 0))
    (make-instance 'matrix-product-state :tensors tensors :centre 0)))

(defun make-matrix-product-state (tensors)
  "The state with TENSORS, a list with one for each site.

Each tensor has three indices: the bond to its left, the site and the bond to its
right, in that order and with any names.  The first bond and the last have
dimension 1.  The entry of the state for some values of the sites is the product
of the matrices that they pick from the tensors.  The state is put in canonical
form, so its tensors are others, with the same product."
  (flet ((fail (expected) (argument-fail 'make-matrix-product-state 'tensors tensors expected)))
    (unless (and (proper-list-p tensors) tensors
                 (every (lambda (tensor) (and (typep tensor 'dense-tensor) (= (rank tensor) 3))) tensors))
      (fail "a list of at least one tensor, each with three indices"))
    (unless (= 1 (dimension-of (first tensors) 0) (dimension-of (first (last tensors)) 2))
      (fail "tensors with bonds of dimension 1 at both ends"))
    (loop for (a b) on tensors for k from 1
          while b
          do (unless (= (dimension-of a 2) (dimension-of b 0))
               (error 'index-mismatch :operator 'make-matrix-product-state :index (bond-name k)
                                      :expected (dimension-of a 2) :actual (dimension-of b 0))))
    (canonical-state 'make-matrix-product-state
                     (coerce (loop for tensor in tensors for k from 0
                                   collect (apply #'rename-indices tensor
                                                  (mapcan #'list (names (indices tensor))
                                                          (list (bond-name k) (site-name k) (bond-name (1+ k))))))
                             'simple-vector))))

(defun tensor-of (operator name value indices &optional element-type)
  "The tensor with INDICES and the entries VALUE, the argument NAME of OPERATOR, which
signals the errors that MAKE-TENSOR finds in it."
  (handler-case (make-tensor indices :initial-contents value :element-type element-type)
    (argument-error () (argument-fail operator name value (format nil "numbers in sequences or an array with the dimensions ~S"
                                                                  (mapcar #'second indices))))
    (out-of-range (condition) (range-fail operator (out-of-range-value condition)))))

(defun product-state (vectors)
  "The state that is the product of VECTORS, a list of one sequence of numbers for
each site: its entries, of which there is at least one."
  (unless (and (proper-list-p vectors) vectors
               (every (lambda (vector) (or (and (vectorp vector) (plusp (length vector))) (and (consp vector) (proper-list-p vector))))
                      vectors))
    (argument-fail 'product-state 'vectors vectors "a list of at least one sequence, each with at least one number"))
  (canonical-state 'product-state
                   (coerce (loop for vector in vectors for k from 0
                                 for tensor = (tensor-of 'product-state 'vectors vector (list (list (site-name k) (length vector))))
                                 collect (split-index tensor (site-name k)
                                                      (list (list (bond-name k) 1) (list (site-name k) (length vector))
                                                            (list (bond-name (1+ k)) 1))))
                           'simple-vector)))

(defun check-dimensions (operator dimensions)
  "Signal ARGUMENT-ERROR from OPERATOR unless DIMENSIONS is a list of at least one
positive integer."
  (unless (and (proper-list-p dimensions) dimensions (every (lambda (d) (typep d '(integer 1))) dimensions))
    (argument-fail operator 'dimensions dimensions "a list of at least one positive integer")))

(defun matrix-product-state-from-vector (vector dimensions &key maximum-bond (maximum-discarded-weight 1d-28) tie-tolerance)
  "The state with the entries VECTOR, a sequence of numbers, of sites with the list
DIMENSIONS.  The last site varies fastest along VECTOR.

The limits truncate each bond, as in TRUNCATE-BONDS, and the values returned are
the same.  By default MAXIMUM-DISCARDED-WEIGHT is 1e-28, which drops Schmidt values
that are zero but for rounding, about 1e-14 of the norm and less.  Without it, a
bond is as large as its place in the chain allows, whatever the vector; NIL asks
for that."
  (check-dimensions 'matrix-product-state-from-vector dimensions)
  (let* ((limits (limits-list 'matrix-product-state-from-vector maximum-bond maximum-discarded-weight tie-tolerance))
         (n (length dimensions)) (tensors (make-array n)) (lost 0d0) (tie-p nil) (left (reduce #'* dimensions))
         ;; What is still whole: the sites to the left as one index, and a bond.
         (rest (split-index (tensor-of 'matrix-product-state-from-vector 'vector vector (list (list :left left)))
                            :left (list (list :left left) (list (bond-name n) 1)))))
    (check-norm 'matrix-product-state-from-vector rest)
    (loop for k from (1- n) above 0 for dimension in (reverse dimensions)
          do (setf left (/ left dimension))
             (let ((factors (apply #'svd (split-index rest :left (list (list :left left) (list (site-name k) dimension)))
                                   '(:left) :bond (bond-name k) limits)))
               (setf (aref tensors k) (right-factor factors)
                     rest (permute-indices (scaled-rows (permute-indices (left-factor factors) (list (bond-name k) :left))
                                                        (singular-values factors) 'matrix-product-state-from-vector)
                                           (list :left (bond-name k))))
               (incf lost (* (- 1 lost) (discarded-weight factors)))
               (when (svd-split-tie-p factors) (setf tie-p t))))
    (setf (aref tensors 0) (split-index rest :left (list (list (bond-name 0) 1) (list (site-name 0) (first dimensions)))))
    (values (make-instance 'matrix-product-state :tensors tensors :centre 0) lost tie-p)))

(defun random-matrix-product-state (dimensions maximum-bond source &key (element-type '(complex double-float)))
  "A random state of norm 1, of sites with the list DIMENSIONS.

Each of its tensors, read with its left bond as rows, is a matrix with orthonormal
rows, drawn uniformly from all of that size and independently of the others.  Its
bonds have the dimension MAXIMUM-BOND, or less where the sites to one side don't
allow it.  This is not the uniform distribution over all states of the chain.

SOURCE is what MAKE-RANDOM-SOURCE returns, or a function like it.  ELEMENT-TYPE is
\(COMPLEX DOUBLE-FLOAT) or DOUBLE-FLOAT.  The same numbers give the same state to
within rounding, since Lisps differ in the last digits of a sine or a logarithm."
  (check-dimensions 'random-matrix-product-state dimensions)
  (unless (typep maximum-bond '(integer 1))
    (argument-fail 'random-matrix-product-state 'maximum-bond maximum-bond "a positive integer"))
  (check-source 'random-matrix-product-state source)
  (let ((complex (cond ((equal element-type '(complex double-float)) t)
                       ((equal element-type 'double-float) nil)
                       (t (argument-fail 'random-matrix-product-state 'element-type element-type
                                         "DOUBLE-FLOAT or (COMPLEX DOUBLE-FLOAT)"))))
        (tensors (make-array (length dimensions))) (left (reduce #'* dimensions)) (right 1))
    (loop for k from (1- (length dimensions)) downto 0 for dimension in (reverse dimensions)
          do (setf left (/ left dimension))
             (let* ((bond (min maximum-bond left (* dimension right))) (size (* bond dimension right)))
               (flet ((deviates ()
                        (let ((parts (make-parts size)))
                          (dotimes (i size parts)
                            (setf (aref parts i) (normal-deviate 'random-matrix-product-state source))))))
                 (let* ((re (deviates)) (im (when complex (deviates)))
                        (indices (list (make-index (bond-name k) bond) (make-index (site-name k) dimension)
                                       (make-index (bond-name (1+ k)) right))))
                   ;; LQ makes the diagonal of L positive, so that Q depends on the
                   ;; matrix alone; and a matrix of normal deviates is as likely as
                   ;; its product with a unitary one, so Q is too.
                   (setf (aref tensors k)
                         (rename-indices (right-factor (lq (dense-tensor-from indices re im) (list (bond-name k)) :bond :carry))
                                         :carry (bond-name k))
                         right bond)))))
    (make-instance 'matrix-product-state :tensors tensors :centre 0)))
