;;;; tests/chains.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; What the library's states are compared with: their dense vectors, summed from
;;;; their tensors in exact integers by the definition.  As in tests/reference.lisp,
;;;; nothing here uses the library's arithmetic.

(in-package #:cl-dmrg/tests)

(defun tensors-of (state)
  "Copies of the tensors of STATE."
  (loop for k below (site-count state) collect (site-tensor state k)))

(defun exact-vector (tensors)
  "The dense vector of the list TENSORS, each with a left bond, a site and a right
bond, as an exact matrix of one column.  The last site varies fastest."
  (let ((rows (matrix-from 1 1 (constantly 1))))
    (dolist (tensor tensors (exact-matrix rows (length tensors)))
      (destructuring-bind (left dimension right) (dimensions-of tensor)
        (let ((entries (make-array (list left dimension right))))
          (dolist (at (all-subscripts (list left dimension right)))
            (setf (apply #'aref entries at) (exact (apply #'element tensor at))))
          (setf rows (matrix-from (* dimension (array-dimension rows 0)) right
                                  (lambda (outcome j)
                                    (multiple-value-bind (before value) (floor outcome dimension)
                                      (loop for i below left sum (* (aref rows before i) (aref entries i value j))))))))))))

(defun exact-state (state)
  "The dense vector of STATE as an exact matrix of one column."
  (exact-vector (tensors-of state)))

(defun exact-column (vector)
  "VECTOR, of double-floats or complex ones, as an exact matrix of one column."
  (exact-matrix (matrix-from (length vector) 1 (lambda (i j) (declare (ignore j)) (exact (elt vector i)))) 1))

(defun chain-size (state)
  "The size that errors in STATE are measured by: the number of sites times the
largest number of rows of a tensor."
  (* (site-count state)
     (loop for (left dimension right) in (mapcar #'dimensions-of (tensors-of state)) maximize (max (* left dimension) (* dimension right)))))

(defparameter *state-tolerance* 20
  "The error allowed in a state, in units of its size times 2^-53 and its norm: about
four times the largest measured (notes/m2-measurements.md).")

(defun slack-of (size)
  "The error allowed for a state of SIZE, relative to its norm."
  (* *state-tolerance* size (expt 2d0 -53)))

(defun same-vector-p (a b size)
  "True when the exact columns A and B agree to within the tolerance for SIZE, beside
B."
  (<= (relative-size (minus a b) b) (slack-of size)))

(defun canonical-p (state)
  "True when the tensors of STATE to either side of its centre are orthonormal."
  (loop for tensor in (tensors-of state) for k from 0
        always (let ((left (list :bond k)) (site (list :site k)) (right (list :bond (1+ k))) (n (size tensor)))
                 (cond ((< k (orthogonality-centre state)) (orthonormal-columns-p (as-matrix tensor (list left site) (list right)) n))
                       ((> k (orthogonality-centre state))
                        (orthonormal-columns-p (star (as-matrix tensor (list left) (list site right))) n))
                       (t t)))))

;;; ------------------------------------------------------------------
;;; Random chains, which aren't in canonical form

(defun some-dimensions (prng count &optional (most 3))
  "COUNT dimensions of sites from 1 to MOST, few of them 1."
  (loop repeat count collect (if (zerop (prng-below prng 8)) 1 (+ 2 (prng-below prng (1- most))))))

(defun some-tensors (prng dimensions bond complex)
  "A list of tensors of random numbers for sites with DIMENSIONS, with bonds of up to
BOND, some larger than the chain needs."
  (let ((right 1))
    (loop for (dimension . more) on dimensions for k from 0
          collect (let ((left right))
                    (setf right (if more (1+ (prng-below prng bond)) 1))
                    (random-tensor prng (list (list 'l left) (list 's dimension) (list 'r right)) complex)))))

(defun some-state (prng &key (sites (1+ (prng-below prng 5))) (bond 4) (complex (zerop (prng-below prng 2))) (most 3))
  "A random state that isn't zero, with its centre anywhere."
  (let ((state (make-matrix-product-state (some-tensors prng (some-dimensions prng sites most) bond complex))))
    (if (zerop (norm state))
        (some-state prng :sites sites :bond bond :complex complex :most most)
        (move-centre state (prng-below prng sites)))))

;;; ------------------------------------------------------------------
;;; Exact operators and means

(defun some-operator (prng dimension complex)
  "A random DIMENSION x DIMENSION array of small integers, or complex ones."
  (matrix-from dimension dimension
               (lambda (i j)
                 (declare (ignore i j))
                 (let ((a (- (prng-below prng 7) 3))) (if complex (complex a (- (prng-below prng 7) 3)) a)))))

(defun applied-exactly (operator site dimensions column)
  "The exact COLUMN, a state of sites with DIMENSIONS, with OPERATOR, an array of whole
numbers, applied at SITE."
  (let ((stride (reduce #'* (nthcdr (1+ site) dimensions))) (dimension (nth site dimensions)) (entries (exact-matrix-entries column)))
    (exact-matrix (matrix-from (rows-of column) 1
                               (lambda (i j)
                                 (declare (ignore j))
                                 (let ((value (mod (floor i stride) dimension)))
                                   (loop for other below dimension
                                         sum (* (aref operator value other) (aref entries (+ i (* stride (- other value))) 0))))))
                  (exact-matrix-factors column))))

(defun exact-product (a b)
  "The inner product of the exact columns A and B, the first conjugated, in units of
2^-1074 to the power of all their factors."
  (aref (exact-matrix-entries (times (star a) b)) 0 0))

(defun signed-quotient (x y)
  "The integer X, of either sign, or complex number with integer parts, over the
positive integer Y, as a double-float or a complex one."
  (flet ((part (x) (if (minusp x) (- (quotient (- x) y)) (quotient x y))))
    (if (complexp x) (complex (part (realpart x)) (part (imagpart x))) (part x))))

(defun exact-mean (operators dimensions column)
  "The mean of the product of OPERATORS, a list of (site array of whole numbers), in the
exact COLUMN, as a number correct to a few units in the last place."
  (let ((image column))
    (loop for (site operator) in operators do (setf image (applied-exactly operator site dimensions image)))
    (signed-quotient (exact-product column image) (exact-product column column))))

(defun operator-size (operator)
  "The norm of an array of whole numbers."
  (sqrt (coerce (square-sum operator) 'double-float)))

;;; ------------------------------------------------------------------
;;; States with known entanglement, and their entries

(defun ghz-vector (sites)
  "The entries of the GHZ state of SITES sites of dimension 2."
  (let ((vector (make-array (expt 2 sites) :initial-element 0)) (x (/ (sqrt 2d0))))
    (setf (aref vector 0) x (aref vector (1- (length vector))) x)
    vector))

(defun w-vector (sites)
  "The entries of the W state of SITES sites: one of them is 1, any one alike."
  (let ((vector (make-array (expt 2 sites) :initial-element 0)))
    (dotimes (k sites vector) (setf (aref vector (ash 1 k)) (/ (sqrt (coerce sites 'double-float)))))))

(defun singlets (pairs)
  "The state of PAIRS singlets, each of two neighbours."
  (let ((x (/ (sqrt 2d0))))
    (make-matrix-product-state
     (loop repeat pairs
           collect (make-tensor '((l 1) (s 2) (r 2)) :initial-contents '(((1 0) (0 1))))
           collect (make-tensor '((l 2) (s 2) (r 1)) :initial-contents `(((0) (,x)) ((,(- x)) (0))))))))

(defun entropy-of-shares (&rest shares)
  "Minus the sum of p ln p over SHARES."
  (- (loop for p in shares sum (if (zerop p) 0 (* p (log (coerce p 'double-float)))))))

;;; ------------------------------------------------------------------
;;; Frequencies

(defun binomial-tail (count trials probability)
  "The probability of COUNT successes or more in TRIALS, each with PROBABILITY, from
above 0 to below 1."
  (let* ((p (coerce probability 'double-float)) (odds (/ p (- 1 p)))
         ;; That of COUNT, by its logarithm, and then each from the one before.
         (term (exp (+ (loop for i below count sum (log (/ (coerce (- trials i) 'double-float) (1+ i))))
                       (* count (log p)) (* (- trials count) (log (- 1 p)))))))
    (loop for k from count to trials
          sum term
          do (setf term (* term odds (/ (- trials k) (1+ k))))
          until (< term 1d-30))))

(defun plausible-count-p (count trials probability tests)
  "True unless COUNT successes in TRIALS lie so far out in either tail of the binomial
distribution with PROBABILITY that one of TESTS such counts would do so less than
once in a million times."
  (let ((limit (/ 1d-6 (* 2 tests))))
    (and (>= (binomial-tail count trials probability) limit)
         (>= (binomial-tail (- trials count) trials (- 1 probability)) limit))))
