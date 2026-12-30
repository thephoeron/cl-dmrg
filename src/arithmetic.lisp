;;;; src/arithmetic.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Loops over vectors of double-floats.  A complex vector is two of these, its
;;;; real parts and its imaginary parts, and where a function takes both, NIL
;;;; for the second means a real vector.
;;;;
;;;; Range.  CLISP signals an error where a product underflows, and the other
;;;; Lisps give zero.  To run alike everywhere, a computation
;;;;
;;;;   1. multiplies its input by a power of two, which is exact, so that the
;;;;      largest part lies in [1/2, 1), and sets parts below 2^-400 to zero
;;;;      (GATHERED does both);
;;;;   2. sets to zero again whatever falls below 2^-400 in a column that it
;;;;      changes and will multiply later (FLOORED);
;;;;   3. multiplies its result back, or finds that it doesn't fit (RESCALE).
;;;;
;;;; A product of two parts is then zero or at least 2^-800.  A sum of such
;;;; products is a multiple of the last place of the smallest, so it is zero or
;;;; at least 2^-852, clear of 2^-1022, where underflow begins.  What is lost is
;;;; below 2^-400 of the largest part, about 1e-120, where rounding already
;;;; costs 2^-53.
;;;;
;;;; The loops run without safety checks.  Their callers, all in this library,
;;;; pass offsets that lie inside the vectors.

(in-package #:cl-dmrg/arithmetic)

(deftype parts ()
  "The real or the imaginary parts of a tensor or a matrix."
  '(simple-array double-float (*)))

(deftype offset ()
  "A place in a vector of parts, or a count of them."
  '(integer 0 #.(min (1- array-dimension-limit) most-positive-fixnum)))

(defmacro with-fast-floats (&body body)
  "Compile BODY for speed, without safety checks, and with floats unboxed in
LispWorks, which needs to be told."
  `(locally (declare (optimize (speed 3) (safety 0) (debug 0) #+lispworks (float 0)))
     ,@body))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +floor-exponent+ -400
    "Parts below 2 to this power count as zero, once the largest is near 1.")
  (defconstant +floor+ (scale-float 1d0 -400)
    "2 to the power +FLOOR-EXPONENT+.")
  (defconstant +unit+ (scale-float 1d0 -53)
    "Half the distance from 1 to the next double-float: the largest relative error
of one rounding."))

(defun make-parts (size)
  "A fresh vector of SIZE zeros."
  (make-array size :element-type 'double-float :initial-element 0d0))

(defun finite-double (value)
  "The real VALUE as a double-float, or NIL when it is NaN, infinite or too large.
What isn't a double-float is compared as a rational first, because Lisps differ
on a conversion out of range: some signal one error or another, and some return
an infinity.  A number too small for a normalised double-float becomes 0, as
CLISP has no smaller ones."
  (handler-case
      (if (typep value 'double-float)
          (and (<= (- most-positive-double-float) value most-positive-double-float)
               (if (< (abs value) (scale-float 1d0 -1022)) 0d0 value))
          (let* ((exact (rational value)) (size (abs exact)))
            (cond ((> size (rational most-positive-double-float)) nil)
                  ((< size (expt 2 -1022)) 0d0)
                  (t (coerce exact 'double-float)))))
    (error () nil)))

;;; ------------------------------------------------------------------
;;; Single numbers

(declaim (inline floored))
(defun floored (x)
  "The double-float X, or zero when it is below 2^-400."
  (declare (type double-float x))
  (if (< (abs x) +floor+) 0d0 x))

(defun modulus (a b)
  "|A + iB|, for parts that are zero or at least 2^-852 and not much above 1."
  (declare (type double-float a b))
  (let* ((big (max (abs a) (abs b))) (small (min (abs a) (abs b))))
    (if (zerop big)
        0d0
        (let ((ratio (/ small big)))
          (declare (type (double-float 0d0 1d0) ratio))
          ;; The square of a smaller ratio can't change 1, and might underflow.
          (if (< ratio 1d-12) big (* big (sqrt (+ 1 (* ratio ratio)))))))))

(defun part-exponent (x)
  "The integer E with 2^(E-1) <= |X| < 2^E, for a double-float X other than 0."
  (nth-value 1 (decode-float x)))

(defun scaled-back (x exponent)
  "X times 2^EXPONENT; zero when that is below 2^-1022, and NIL when it is too
large for a double-float."
  (if (zerop x)
      0d0
      (let ((top (+ (part-exponent x) exponent)))
        (cond ((> top 1024) nil)
              ((< top -1021) 0d0)
              ;; In two steps, since 2^EXPONENT itself may be out of range.
              (t (let ((half (truncate exponent 2)))
                   (scale-float (scale-float x half) (- exponent half))))))))

;;; ------------------------------------------------------------------
;;; Columns: COUNT parts of a vector from a given place on

(defun dot (x at-x y at-y count)
  "The sum of X[AT-X + i] Y[AT-Y + i] for i below COUNT."
  (declare (type parts x y) (type offset at-x at-y count))
  (with-fast-floats
    (let ((sum 0d0))
      (declare (type double-float sum))
      (dotimes (i count sum)
        (declare (type offset i))
        (incf sum (* (aref x (the offset (+ at-x i))) (aref y (the offset (+ at-y i)))))))))

(defun column-product (xr xi at-x yr yi at-y count)
  "The inner product of two columns, the first one conjugated, as its real and
imaginary parts."
  (values (if (and xi yi)
              (+ (dot xr at-x yr at-y count) (dot xi at-x yi at-y count))
              (dot xr at-x yr at-y count))
          (- (if yi (dot xr at-x yi at-y count) 0d0)
             (if xi (dot xi at-x yr at-y count) 0d0))))

(defun squared-norm (re im at count)
  "The sum of the squared moduli of a column."
  (if im
      (+ (dot re at re at count) (dot im at im at count))
      (dot re at re at count)))

(defun subtract-multiple (f x at-x y at-y count)
  "Y[AT-Y + i] <- Y[AT-Y + i] - F X[AT-X + i] for i below COUNT."
  (declare (type double-float f) (type parts x y) (type offset at-x at-y count))
  (with-fast-floats
    (dotimes (i count y)
      (declare (type offset i))
      (let ((j (+ at-y i)))
        (declare (type offset j))
        (setf (aref y j) (floored (- (aref y j) (* f (aref x (the offset (+ at-x i)))))))))))

(defun subtract-complex-multiple (fr fi xr xi at-x yr yi at-y count)
  "Subtract FR + i FI times the column of X from the column of Y.  Both columns are
real, and FI is not used, when XI is NIL."
  (subtract-multiple fr xr at-x yr at-y count)
  (when xi
    (subtract-multiple (- fi) xi at-x yr at-y count)
    (subtract-multiple fr xi at-x yi at-y count)
    (subtract-multiple fi xr at-x yi at-y count)))

(defun rotate (x p q count c s)
  "Turn two columns of X, at P and Q: p <- C p - S q, and q <- S p + C q."
  (declare (type parts x) (type offset p q count) (type double-float c s))
  (with-fast-floats
    (dotimes (i count x)
      (declare (type offset i))
      (let* ((ip (+ p i)) (iq (+ q i)) (a (aref x ip)) (b (aref x iq)))
        (declare (type offset ip iq) (type double-float a b))
        (setf (aref x ip) (floored (- (* c a) (* s b)))
              (aref x iq) (floored (+ (* s a) (* c b))))))))

(defun turn-phase (re im at count cosine sine)
  "Multiply a complex column by the unit number COSINE - i SINE."
  (declare (type parts re im) (type offset at count) (type double-float cosine sine))
  (with-fast-floats
    (dotimes (i count re)
      (declare (type offset i))
      (let* ((j (+ at i)) (a (aref re j)) (b (aref im j)))
        (declare (type offset j) (type double-float a b))
        (setf (aref re j) (floored (+ (* cosine a) (* sine b)))
              (aref im j) (floored (- (* cosine b) (* sine a))))))))

(defun swap-columns (x p q count)
  "Exchange two columns of X, at P and Q; X may be NIL."
  (when x
    (dotimes (i count) (rotatef (aref x (+ p i)) (aref x (+ q i))))))

(defun divide-column (x at count divisor)
  "Divide a column of X by DIVISOR; X may be NIL."
  (when x
    (loop for i from at below (+ at count) do (setf (aref x i) (floored (/ (aref x i) divisor))))))

;;; ------------------------------------------------------------------
;;; The product of two matrices

(defun add-row (f x at-x y at-y count)
  "Y[AT-Y + i] <- Y[AT-Y + i] + F X[AT-X + i] for i below COUNT."
  (declare (type double-float f) (type parts x y) (type offset at-x at-y count))
  (with-fast-floats
    (dotimes (i count y)
      (declare (type offset i))
      (let ((j (+ at-y i)))
        (declare (type offset j))
        (incf (aref y j) (* f (aref x (the offset (+ at-x i)))))))))

(defun multiply-matrices (ar ai br bi rows inner columns)
  "The product of A, ROWS x INNER, and B, INNER x COLUMNS, both stored by rows.
Returns its real parts, and its imaginary ones unless A and B are real."
  (let ((cr (make-parts (* rows columns)))
        (ci (when (or ai bi) (make-parts (* rows columns))))
        (block 64))
    ;; A block of B's rows at a time, so that they stay in the cache.
    (loop for low from 0 below inner by block
          for high = (min inner (+ low block))
          do (dotimes (i rows)
               (let ((to (* i columns)))
                 (loop for k from low below high
                       for from = (* k columns)
                       for a = (aref ar (+ (* i inner) k))
                       for b = (if ai (aref ai (+ (* i inner) k)) 0d0)
                       do (unless (zerop a)
                            (add-row a br from cr to columns)
                            (when bi (add-row a bi from ci to columns)))
                          (unless (zerop b)
                            (add-row b br from ci to columns)
                            (when bi (add-row (- b) bi from cr to columns)))))))
    (values cr ci)))

;;; ------------------------------------------------------------------
;;; Scaling, and the order of the entries

(defun largest-part (x)
  "The largest absolute value in X."
  (declare (type parts x))
  (with-fast-floats
    (let ((largest 0d0))
      (declare (type double-float largest))
      (dotimes (i (length x) largest)
        (let ((size (abs (aref x i)))) (when (> size largest) (setf largest size)))))))

(defun largest-exponent (re im)
  "The least integer E with every part of RE, and of IM unless it is NIL, below 2^E
in absolute value; NIL when all are zero."
  (let ((largest (if im (max (largest-part re) (largest-part im)) (largest-part re))))
    (if (zerop largest) nil (part-exponent largest))))

(defun gather-run (x from stride y to count smallest first second)
  "Copy COUNT parts of X, STRIDE apart from FROM on, to Y from TO on, each times
FIRST and then SECOND, or as zero when it is below SMALLEST."
  (declare (type parts x y) (type offset from stride to count) (type double-float smallest first second))
  (with-fast-floats
    (dotimes (i count y)
      (declare (type offset i))
      (let ((part (aref x (the offset (+ from (the offset (* i stride)))))))
        (declare (type double-float part))
        (setf (aref y (the offset (+ to i)))
              (if (< (abs part) smallest) 0d0 (* (* part first) second)))))))

(defun gathered (x dimensions order exponent)
  "The parts X of a tensor with DIMENSIONS, the last index varying fastest,
rearranged so that its indices come in ORDER, a list of their positions, and
each multiplied by 2^-EXPONENT, or zero when the product is below 2^-400.  With
NIL for EXPONENT, a plain copy; NIL for X gives NIL."
  (when x
    (let* ((rank (length dimensions))
           (strides (let ((stride 1) (strides '()))
                      (dolist (dimension (reverse dimensions) strides)
                        (push stride strides)
                        (setf stride (* stride dimension)))))
           (counts (coerce (mapcar (lambda (i) (nth i dimensions)) order) 'vector))
           (steps (coerce (mapcar (lambda (i) (nth i strides)) order) 'vector))
           (run (if (zerop rank) 1 (aref counts (1- rank))))
           (step (if (zerop rank) 0 (aref steps (1- rank))))
           (at (make-array rank :initial-element 0))
           (y (make-parts (length x))) (from 0)
           (shift (or exponent 0)) (half (truncate shift 2)))
      ;; In two steps, since 2^-SHIFT itself may be out of range.
      (let ((smallest (if exponent (scale-float 1d0 (max -1022 (+ shift +floor-exponent+))) 0d0))
            (first (scale-float 1d0 (- half))) (second (scale-float 1d0 (- half shift))))
        (loop for to from 0 below (length x) by run
              do (gather-run x from step y to run smallest first second)
                 ;; Go to the next run: count up in the other indices.
                 (loop for axis from (- rank 2) downto 0
                       do (incf from (aref steps axis))
                          (when (< (incf (aref at axis)) (aref counts axis)) (return))
                          (decf from (* (aref counts axis) (aref steps axis)))
                          (setf (aref at axis) 0))))
      y)))

(defun rescale (re im exponent)
  "Multiply the parts RE, and IM unless it is NIL, by 2^EXPONENT in place; one that
falls below 2^-1022 becomes zero.  Returns true, or NIL when a part would be too
large for a double-float, which leaves them as they were."
  (let* ((largest (largest-exponent re im)) (top (when largest (+ largest exponent))))
    (cond ((null largest) t)
          ((> top 1024) nil)
          ((zerop exponent) t)
          (t (dolist (x (list re im) t)
               (when x
                 (if (< top -1021)
                     (fill x 0d0)
                     (let ((half (truncate exponent 2)))
                       (gather-run x 0 1 x 0 (length x)
                                   (if (minusp exponent) (scale-float 1d0 (- -1022 exponent)) 0d0)
                                   (scale-float 1d0 half) (scale-float 1d0 (- exponent half)))))))))))
