;;;; tests/reference.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; What the library's results are compared with.
;;;;
;;;; A double-float is a whole number of units of 2^-1074, so the references here
;;;; compute sums and products exactly, in integers, from definitions, one entry
;;;; at a time.  They read tensors only through INDICES and ELEMENT and share no
;;;; code with the library's arithmetic.
;;;;
;;;; Integers rather than rationals, because SBCL 2.6.11 and 2.7.0 now and then
;;;; allocate 512 MB while they reduce a fraction of a few hundred bits, which can
;;;; exhaust the heap.

(in-package #:cl-dmrg/tests)

(defconstant +units+ 1074
  "Every double-float is a multiple of 2 to minus this power.")

(defun exact (number)
  "NUMBER, a double-float or a complex one, in units of 2^-1074: an integer, or a
complex number with integer parts."
  (flet ((part (x)
           (multiple-value-bind (digits exponent sign) (integer-decode-float (coerce x 'double-float))
             (* sign (ash digits (+ exponent +units+))))))
    (if (complexp number)
        (complex (part (realpart number)) (part (imagpart number)))
        (part number))))

(defun names-of (tensor)
  "The names of TENSOR's indices, in order."
  (mapcar #'index-name (indices tensor)))

(defun dimensions-of (tensor)
  "The dimensions of TENSOR, in order."
  (mapcar #'index-dimension (indices tensor)))

(defun dimension-of (tensor name)
  "The dimension of TENSOR's index NAME."
  (index-dimension (find name (indices tensor) :key #'index-name :test #'equal)))

(defun all-subscripts (dimensions)
  "Every list of subscripts for DIMENSIONS, the last varying fastest."
  (if (null dimensions)
      (list '())
      (let ((rest (all-subscripts (rest dimensions))))
        (loop for i below (first dimensions) append (mapcar (lambda (r) (cons i r)) rest)))))

(defun entry (tensor names subscripts)
  "The exact entry of TENSOR where each of NAMES has the value beside it in
SUBSCRIPTS; NAMES may have more names than TENSOR."
  (exact (apply #'element tensor
                (mapcar (lambda (name) (nth (position name names :test #'equal) subscripts)) (names-of tensor)))))

;;; ------------------------------------------------------------------
;;; Exact matrices

(defstruct (exact-matrix (:constructor exact-matrix (entries factors)))
  "A matrix of exact numbers: the entries of ENTRIES, whole numbers, in units of
2^-1074 to the power FACTORS, how many matrices of floats were multiplied."
  (entries nil :type (array * (* *)) :read-only t)
  (factors 1 :type (integer 0) :read-only t))

(defun matrix-from (rows columns function)
  "The ROWS x COLUMNS array whose entry I, J is (FUNCTION I J)."
  (let ((array (make-array (list rows columns))))
    (dotimes (i rows array) (dotimes (j columns) (setf (aref array i j) (funcall function i j))))))

(defun rows-of (matrix)
  "The number of rows of the exact MATRIX."
  (array-dimension (exact-matrix-entries matrix) 0))

(defun columns-of (matrix)
  "The number of columns of the exact MATRIX."
  (array-dimension (exact-matrix-entries matrix) 1))

(defun as-matrix (tensor rows columns)
  "TENSOR as an exact matrix whose rows are the indices named in ROWS, and whose
columns are those in COLUMNS."
  (flet ((places (names) (all-subscripts (mapcar (lambda (name) (dimension-of tensor name)) names))))
    (let ((down (coerce (places rows) 'vector)) (across (coerce (places columns) 'vector)) (names (append rows columns)))
      (exact-matrix (matrix-from (length down) (length across)
                                 (lambda (i j) (entry tensor names (append (aref down i) (aref across j)))))
                    1))))

(defun product (a b)
  "The product of the arrays of numbers A and B."
  (matrix-from (array-dimension a 0) (array-dimension b 1)
               (lambda (i j) (loop for k below (array-dimension a 1) sum (* (aref a i k) (aref b k j))))))

(defun times (a b)
  "The product of the exact matrices A and B."
  (exact-matrix (product (exact-matrix-entries a) (exact-matrix-entries b))
                (+ (exact-matrix-factors a) (exact-matrix-factors b))))

(defun minus (a b)
  "The exact matrix A - B."
  (let ((x (exact-matrix-entries a)) (y (exact-matrix-entries b))
        (factors (max (exact-matrix-factors a) (exact-matrix-factors b))))
    (flet ((unit-of (matrix) (ash 1 (* +units+ (- factors (exact-matrix-factors matrix))))))
      (let ((p (unit-of a)) (q (unit-of b)))
        (exact-matrix (matrix-from (rows-of a) (columns-of a) (lambda (i j) (- (* p (aref x i j)) (* q (aref y i j)))))
                      factors)))))

(defun star (a)
  "The conjugate transpose of the exact matrix A."
  (exact-matrix (adjoint-of (exact-matrix-entries a)) (exact-matrix-factors a)))

(defun adjoint-of (array)
  "The conjugate transpose of ARRAY."
  (matrix-from (array-dimension array 1) (array-dimension array 0) (lambda (i j) (conjugate (aref array j i)))))

(defun unit (n)
  "The N x N identity, exact."
  (exact-matrix (matrix-from n n (lambda (i j) (if (= i j) 1 0))) 0))

(defun diagonal (values)
  "The exact square matrix with the double-floats VALUES on its diagonal."
  (exact-matrix (matrix-from (length values) (length values) (lambda (i j) (if (= i j) (exact (elt values i)) 0))) 1))

;;; ------------------------------------------------------------------
;;; Sizes

(defun square-sum (array)
  "The sum of the squared moduli of the entries of ARRAY."
  (loop for i below (array-total-size array)
        sum (let ((x (row-major-aref array i))) (+ (expt (realpart x) 2) (expt (imagpart x) 2)))))

(defun quotient (x y)
  "The integer X over the positive integer Y, as a double-float correct to a few
units in the last place."
  (let ((shift (- 80 (- (integer-length x) (integer-length y)))))
    (let ((digits (coerce (if (minusp shift) (floor x (ash y (- shift))) (floor (ash x shift) y)) 'double-float)))
      (cond ((zerop x) 0d0)
            ((> shift 1100) 0d0)
            (t (scale-float digits (- shift)))))))

(defun relative-size (a b)
  "The norm of the exact matrix A over the norm of B, as a double-float.  When B is
zero, 0 if A is too, and otherwise the largest double-float."
  (let ((x (square-sum (exact-matrix-entries a))) (y (square-sum (exact-matrix-entries b)))
        (more (* 2 +units+ (- (exact-matrix-factors b) (exact-matrix-factors a)))))
    (cond ((zerop x) 0d0)
          ((zerop y) most-positive-double-float)
          ((minusp more) (sqrt (quotient x (ash y (- more)))))
          (t (sqrt (quotient (ash x more) y))))))

(defparameter *tolerance* 40
  "The error allowed, in units of N 2^-53 times a norm: four times the largest
measured (notes/m1-measurements.md).")

(defun small-p (error whole n)
  "True when the exact matrix ERROR is small beside WHOLE, for matrices of at most N
rows and columns."
  (<= (relative-size error whole) (* *tolerance* n (expt 2d0 -53))))

(defun orthonormal-columns-p (a n)
  "True when A*A is the identity matrix to within the tolerance for size N."
  (small-p (minus (times (star a) a) (unit (columns-of a))) (unit 1) n))

;;; ------------------------------------------------------------------
;;; Matrices to decompose

(defun integer-unitary (prng n complex)
  "A random N x N array of integers, and the integer it must be divided by to be
exactly unitary: a product of two reflections v*v I - 2 v v*."
  (flet ((reflection ()
           (let ((v (matrix-from n 1 (lambda (i j)
                                       (declare (ignore j))
                                       (let ((a (+ (- (prng-below prng 13) 6) (if (zerop i) 7 0))))
                                         (if complex (complex a (- (prng-below prng 13) 6)) a))))))
             (let ((size (square-sum v)) (outer (product v (adjoint-of v))))
               (values (matrix-from n n (lambda (i j) (- (if (= i j) size 0) (* 2 (aref outer i j))))) size)))))
    (multiple-value-bind (a p) (reflection)
      (multiple-value-bind (b q) (reflection) (values (product a b) (* p q))))))

(defun with-singular-values (prng m n complex values)
  "An M x N array of double-floats whose singular values are the rationals VALUES,
and zeros, but for rounding of the entries."
  (multiple-value-bind (u p) (integer-unitary prng m complex)
    (multiple-value-bind (v q) (integer-unitary prng n complex)
      (let* ((sigma (matrix-from m n (lambda (i j)
                                       (if (and (= i j) (< i (length values)))
                                           (let ((value (elt values i))) (floor (ash (numerator value) 200) (denominator value)))
                                           0))))
             (whole (product u (product sigma v))) (divisor (ash (* p q) 200)))
        (matrix-from m n (lambda (i j)
                           (let ((x (aref whole i j)))
                             (if complex
                                 (complex (quotient (realpart x) divisor) (quotient (imagpart x) divisor))
                                 (quotient x divisor)))))))))

(defun random-number (prng complex)
  "A number with parts in [-2, 2), at times zero or an integer."
  (flet ((part ()
           (case (prng-below prng 6)
             (0 0)
             (1 (- (prng-below prng 5) 2))
             (t (- (* 4 (prng-float prng)) 2d0)))))
    (if complex (complex (coerce (part) 'double-float) (coerce (part) 'double-float)) (part))))

(defun powers (n base)
  "N numbers falling from 1 by the factor BASE."
  (loop for i below n collect (expt base i)))

(defparameter *families*
  (list
   (list :random (lambda (prng m n complex) (matrix-from m n (lambda (i j) (declare (ignore i j)) (random-number prng complex)))))
   (list :zero (lambda (prng m n complex) (declare (ignore prng complex)) (matrix-from m n (constantly 0))))
   (list :rank-one (lambda (prng m n complex) (with-singular-values prng m n complex '(3))))
   (list :deficient (lambda (prng m n complex)
                      (with-singular-values prng m n complex (powers (prng-below prng (min m n)) 1/2))))
   (list :equal-columns (lambda (prng m n complex)
                          (let ((column (loop repeat m collect (random-number prng complex))))
                            (matrix-from m n (lambda (i j) (declare (ignore j)) (nth i column))))))
   (list :zero-lines (lambda (prng m n complex)
                       (let ((row (prng-below prng m)) (column (prng-below prng n)))
                         (matrix-from m n (lambda (i j) (if (or (= i row) (= j column)) 0 (random-number prng complex)))))))
   (list :diagonal (lambda (prng m n complex)
                     (matrix-from m n (lambda (i j) (if (= i j) (random-number prng complex) 0)))))
   (list :unitary (lambda (prng m n complex) (with-singular-values prng m n complex (powers (min m n) 1))))
   (list :pairs-tied (lambda (prng m n complex)
                       (with-singular-values prng m n complex (loop for i below (min m n) collect (expt 1/2 (floor i 2))))))
   (list :nearly-tied (lambda (prng m n complex)
                        (with-singular-values prng m n complex (loop for i below (min m n) collect (- 1 (* i (expt 10 -15)))))))
   (list :graded (lambda (prng m n complex) (with-singular-values prng m n complex (powers (min m n) 1/300))))
   (list :badly-scaled (lambda (prng m n complex)
                         (matrix-from m n (lambda (i j) (declare (ignore i)) (* (expt 10d0 (- (* 3 j))) (random-number prng complex))))))
   (list :far-apart (lambda (prng m n complex)
                      (matrix-from m n (lambda (i j)
                                         (declare (ignore i))
                                         (* (if (evenp j) 1d300 1d-300) (random-number prng complex))))))
   (list :huge (lambda (prng m n complex)
                 (matrix-from m n (lambda (i j) (declare (ignore i j)) (* 1d300 (random-number prng complex))))))
   (list :dying (lambda (prng m n complex)
                  ;; Rows that fall from 1 to 2^-395, just above the floor of 2^-400.
                  (matrix-from m n (lambda (i j)
                                     (declare (ignore j))
                                     (* (expt 2d0 (- (floor (* 395 i) (max 1 (1- m))))) (random-number prng complex))))))
   (list :tiny (lambda (prng m n complex)
                 (matrix-from m n (lambda (i j) (declare (ignore i j)) (* 1d-300 (random-number prng complex))))))
   (list :hilbert (lambda (prng m n complex)
                    (declare (ignore prng))
                    (matrix-from m n (lambda (i j) (if complex (complex (/ (+ i j 1)) (/ (+ i j 2))) (/ (+ i j 1))))))))
  "Kinds of matrix: a name, and a function of a generator, the numbers of rows and
columns, and whether to be complex.")

(defun family-matrix (family m n complex seed)
  "The M x N matrix of the kind FAMILY that SEED gives, as a tensor with indices ROW
and COLUMN."
  (let ((matrix (funcall (second (assoc family *families*)) (make-prng seed) m n complex)))
    (matrix-tensor matrix complex)))

(defun matrix-tensor (matrix &optional complex)
  "MATRIX, of any numbers, as a tensor with indices ROW and COLUMN."
  (make-tensor (list (list 'row (array-dimension matrix 0)) (list 'column (array-dimension matrix 1)))
               :initial-contents matrix :element-type (when complex '(complex double-float))))
