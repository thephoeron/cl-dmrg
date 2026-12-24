;;;; tests/reference.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; What the library's results are compared with.
;;;;
;;;; RATIONAL turns a double-float into its exact value, so the references here
;;;; compute sums, products and errors exactly, from definitions, one entry at a
;;;; time.  They read tensors only through INDICES and ELEMENT and share no code
;;;; with the library's arithmetic.  A matrix is a two-dimensional array of
;;;; rational or complex rational numbers.

(in-package #:cl-dmrg/tests)

(defun exact (number)
  "The exact value of NUMBER, whose parts may be floats."
  (if (complexp number)
      (complex (rational (realpart number)) (rational (imagpart number)))
      (rational number)))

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

(defun as-matrix (tensor rows columns)
  "TENSOR as an exact matrix whose rows are the indices named in ROWS, and whose
columns are those in COLUMNS."
  (flet ((places (names) (all-subscripts (mapcar (lambda (name) (dimension-of tensor name)) names))))
    (let* ((down (places rows)) (across (places columns)) (matrix (make-array (list (length down) (length across)))))
      (loop for r in down for i from 0
            do (loop for c in across for j from 0
                     do (setf (aref matrix i j) (entry tensor (append rows columns) (append r c)))))
      matrix)))

(defun matrix-from (rows columns function)
  "The ROWS x COLUMNS matrix whose entry I, J is (FUNCTION I J)."
  (let ((matrix (make-array (list rows columns))))
    (dotimes (i rows matrix) (dotimes (j columns) (setf (aref matrix i j) (funcall function i j))))))

(defun times (a b)
  "The product of the matrices A and B."
  (matrix-from (array-dimension a 0) (array-dimension b 1)
               (lambda (i j) (loop for k below (array-dimension a 1) sum (* (aref a i k) (aref b k j))))))

(defun minus (a b)
  "The matrix A - B."
  (matrix-from (array-dimension a 0) (array-dimension a 1) (lambda (i j) (- (aref a i j) (aref b i j)))))

(defun star (a)
  "The conjugate transpose of the matrix A."
  (matrix-from (array-dimension a 1) (array-dimension a 0) (lambda (i j) (conjugate (aref a j i)))))

(defun unit (n)
  "The N x N identity matrix."
  (matrix-from n n (lambda (i j) (if (= i j) 1 0))))

(defun diagonal (values)
  "The square matrix with the exact VALUES on its diagonal."
  (matrix-from (length values) (length values) (lambda (i j) (if (= i j) (exact (elt values i)) 0))))

(defun square-sum (a)
  "The sum of the squared moduli of the entries of the array A."
  (loop for i below (array-total-size a)
        sum (let ((x (row-major-aref a i))) (+ (expt (realpart x) 2) (expt (imagpart x) 2)))))

(defparameter *tolerance* 40
  "The error allowed, in units of N 2^-53 times a norm: four times the largest
measured (notes/m1-measurements.md).")

(defun small-p (error whole n &optional (tolerance *tolerance*))
  "True when the matrix ERROR is small beside one whose squared norm is WHOLE, for
matrices of at most N rows and columns.  The comparison is exact."
  (<= (square-sum error) (* whole (expt (* tolerance n (expt 2 -53)) 2))))

(defun orthonormal-columns-p (a n)
  "True when A*A is the identity matrix to within the tolerance for size N."
  (let ((k (array-dimension a 1))) (small-p (minus (times (star a) a) (unit k)) 1 n)))

(defun ratio-root (x y)
  "The square root of X / Y, for rationals, as a double-float; 0 when Y is."
  (if (zerop y) 0d0 (sqrt (coerce (/ x y) 'double-float))))

;;; ------------------------------------------------------------------
;;; Matrices to decompose

(defun rational-unitary (prng n complex)
  "A random N x N matrix of rational numbers that is exactly unitary: a product of
two reflections I - 2 v v* / v*v."
  (flet ((reflection ()
           (let* ((v (matrix-from n 1 (lambda (i j)
                                        (declare (ignore j))
                                        (let ((a (- (prng-below prng 13) 6)) (b (if complex (- (prng-below prng 13) 6) 0)))
                                          (if (= i 0) (complex (+ a 7) b) (complex a b))))))
                  (size (square-sum v)) (outer (times v (star v))))
             (matrix-from n n (lambda (i j) (- (if (= i j) 1 0) (/ (* 2 (aref outer i j)) size)))))))
    (times (reflection) (reflection))))

(defun with-singular-values (prng m n complex values)
  "An exact M x N matrix whose singular values are VALUES, and zeros."
  (let ((u (rational-unitary prng m complex)) (v (rational-unitary prng n complex)))
    (times u (times (matrix-from m n (lambda (i j) (if (and (= i j) (< i (length values))) (exact (elt values i)) 0))) v))))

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
