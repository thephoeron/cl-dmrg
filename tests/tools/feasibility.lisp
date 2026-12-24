;;;; tests/tools/feasibility.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Step 0 of milestone 1 (notes/M1-PLAN.md): is a one-sided Jacobi singular
;;;; value decomposition in portable Common Lisp accurate and fast enough?
;;;; This is a bare version of the algorithm, written before the library and
;;;; independent of it.  Its results are in notes/m1-measurements.md.
;;;;
;;;; It needs Quicklisp and cl-falsify, whose seeded generator makes the same
;;;; matrices on every Lisp.  In any Lisp, from the repository root, compile it,
;;;; since some Lisps would otherwise interpret it, and load it:
;;;;   (load (compile-file "tests/tools/feasibility.lisp"))
;;;; Two environment variables choose the work: FEASIBILITY_SIZES, the sizes
;;;; whose accuracy is measured (8,16,32 by default), and FEASIBILITY_TIMES,
;;;; the sizes that are timed (32 by default).  It prints Markdown tables, then
;;;; FEASIBILITY-DONE.
;;;;
;;;; A matrix is stored by columns, as a vector of real parts and, when it is
;;;; complex, one of imaginary parts.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (unless (find-package "CL-FALSIFY")
    (load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
    (funcall (intern "QUICKLOAD" "QL") "cl-falsify" :silent t)))

(defpackage #:cl-dmrg/feasibility
  (:use #:cl)
  (:import-from #:cl-falsify #:make-prng #:prng-float))
(in-package #:cl-dmrg/feasibility)

(deftype parts ()
  "The real or the imaginary parts of a matrix, by columns."
  '(simple-array double-float (*)))

(deftype size ()
  "An offset into a vector of parts, or a count of them."
  '(integer 0 #.(min (1- array-dimension-limit) most-positive-fixnum)))

(defmacro with-fast-floats (&body body)
  "BODY compiled for speed, with floats unboxed where the Lisp can."
  `(locally (declare (optimize (speed 3) (safety 0) (debug 0) #+lispworks (float 0)))
     ,@body))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +floor+ (scale-float 1d0 -400)
    "Parts below this size count as zero, once the largest is near 1.")
  (defconstant +shortest-squared+ (scale-float 1d0 -680)
    "Columns whose squared norm is below this, a norm of 2^-340, count as zero.")
  (defconstant +unit+ (scale-float 1d0 -53)
    "Half the distance from 1 to the next double-float."))

(defun make-parts (size)
  "SIZE zeros."
  (make-array size :element-type 'double-float :initial-element 0d0))

;;; ------------------------------------------------------------------
;;; Kernels

(declaim (inline floored))
(defun floored (x)
  "X, or zero when it is below +FLOOR+."
  (declare (type double-float x))
  (if (< (abs x) +floor+) 0d0 x))

(defun dot (x at-x y at-y count)
  "The sum of X[AT-X + i] Y[AT-Y + i] for i below COUNT."
  (declare (type parts x y) (type size at-x at-y count))
  (with-fast-floats
    (let ((sum 0d0))
      (declare (type double-float sum))
      (dotimes (i count sum)
        (declare (type size i))
        (incf sum (* (aref x (the size (+ at-x i))) (aref y (the size (+ at-y i)))))))))

(defun subtract-multiple (f x at-x y at-y count)
  "Y[AT-Y + i] <- Y[AT-Y + i] - F X[AT-X + i] for i below COUNT."
  (declare (type double-float f) (type parts x y) (type size at-x at-y count))
  (with-fast-floats
    (dotimes (i count y)
      (declare (type size i))
      (let ((j (+ at-y i)))
        (declare (type size j))
        (setf (aref y j) (floored (- (aref y j) (* f (aref x (the size (+ at-x i)))))))))))

(defun rotate (x p q count c s)
  "Turn the columns of X at P and Q: p <- C p - S q, and q <- S p + C q."
  (declare (type parts x) (type size p q count) (type double-float c s))
  (with-fast-floats
    (dotimes (i count x)
      (declare (type size i))
      (let* ((ip (+ p i)) (iq (+ q i)) (a (aref x ip)) (b (aref x iq)))
        (declare (type size ip iq) (type double-float a b))
        (setf (aref x ip) (floored (- (* c a) (* s b)))
              (aref x iq) (floored (+ (* s a) (* c b))))))))

(defun turn-phase (re im q count cosine sine)
  "Multiply the complex column at Q by the unit number COSINE - i SINE."
  (declare (type parts re im) (type size q count) (type double-float cosine sine))
  (with-fast-floats
    (dotimes (i count re)
      (declare (type size i))
      (let* ((j (+ q i)) (a (aref re j)) (b (aref im j)))
        (declare (type size j) (type double-float a b))
        (setf (aref re j) (floored (+ (* cosine a) (* sine b)))
              (aref im j) (floored (- (* cosine b) (* sine a))))))))

(defun modulus (a b)
  "|A + iB|, with no square that underflows."
  (declare (type double-float a b))
  (let* ((big (max (abs a) (abs b))) (small (min (abs a) (abs b))))
    (if (zerop big)
        0d0
        (let ((ratio (/ small big)))
          (if (< ratio 1d-12) big (* big (sqrt (the (double-float 0d0) (+ 1 (* ratio ratio))))))))))

(defun column-product (re im p q count)
  "The inner product of the columns at P and Q, the first one conjugated: its
real and imaginary parts.  IM is NIL for a real matrix."
  (if im
      (values (+ (dot re p re q count) (dot im p im q count))
              (- (dot re p im q count) (dot im p re q count)))
      (values (dot re p re q count) 0d0)))

(defun squared-norm (re im p count)
  "The sum of the squared moduli of the COUNT entries from P."
  (values (column-product re im p p count)))

;;; ------------------------------------------------------------------
;;; One-sided Jacobi

(defun swap-columns (x p q count)
  "Exchange the columns of X at P and Q."
  (dotimes (i count x) (rotatef (aref x (+ p i)) (aref x (+ q i)))))

(defun jacobi (re im m n &key swap (limit 30))
  "Make the N columns of the M x N matrix RE + i IM orthogonal, in place, by
plane rotations in row-cyclic order.  Returns the N x N product of the
rotations, as one or two vectors, and the number of sweeps, or NIL past
LIMIT.  With SWAP, the longest column left comes first in each row of pairs, as
de Rijk's pivoting has it."
  (let ((wr (make-parts (* n n))) (wi (when im (make-parts (* n n))))
        (norms (make-parts n))
        (tolerance (* (sqrt (coerce m 'double-float)) +unit+)))
    (dotimes (j n) (setf (aref wr (+ j (* j n))) 1d0))
    (loop
      for sweep from 1 to limit
      for turned = 0
      do (dotimes (j n)
           (let ((norm (squared-norm re im (* j m) m)))
             ;; A column this short can't be made orthogonal to the others, since
             ;; +FLOOR+ takes too much of it, so it counts as zero.
             (when (< norm +shortest-squared+)
               (setf norm 0d0)
               (dolist (x (list re im)) (when x (fill x 0d0 :start (* j m) :end (* (1+ j) m)))))
             (setf (aref norms j) norm)))
         (dotimes (p (1- n))
           (when swap
             (let ((longest p))
               (loop for q from (1+ p) below n
                     do (when (> (aref norms q) (aref norms longest)) (setf longest q)))
               (unless (= longest p)
                 (rotatef (aref norms p) (aref norms longest))
                 (dolist (x (list re im)) (when x (swap-columns x (* p m) (* longest m) m)))
                 (dolist (x (list wr wi)) (when x (swap-columns x (* p n) (* longest n) n))))))
           (loop
             for q from (1+ p) below n
             do (multiple-value-bind (gr gi) (column-product re im (* p m) (* q m) m)
                  (let* ((size (modulus gr gi)) (a (aref norms p)) (b (aref norms q))
                         ;; A phase makes a complex product positive; a real one keeps its sign.
                         (g (if im size gr)))
                    (when (> size (* tolerance (sqrt a) (sqrt b)))
                      (incf turned)
                      (let* ((zeta (/ (- b a) (* 2 g)))
                             (tangent (/ (if (minusp zeta) -1d0 1d0)
                                         (+ (abs zeta) (sqrt (+ 1 (* zeta zeta))))))
                             (c (/ (sqrt (+ 1 (* tangent tangent))))) (s (* c tangent)))
                        (when im
                          (let ((cosine (floored (/ gr size))) (sine (floored (/ gi size))))
                            (turn-phase re im (* q m) m cosine sine)
                            (turn-phase wr wi (* q n) n cosine sine)
                            (rotate im (* p m) (* q m) m c s)
                            (rotate wi (* p n) (* q n) n c s)))
                        (rotate re (* p m) (* q m) m c s)
                        (rotate wr (* p n) (* q n) n c s)
                        ;; The shorter column's norm loses digits when it shrinks a lot.
                        (flet ((updated (old change at)
                                 (let ((new (+ old change)))
                                   (if (> new (* 0.01d0 old)) new (squared-norm re im (* at m) m)))))
                          (setf (aref norms p) (updated a (- (* tangent g)) p)
                                (aref norms q) (updated b (* tangent g) q)))))))))
         (when (zerop turned) (return (values wr wi sweep)))
      finally (return (values wr wi nil)))))

;;; ------------------------------------------------------------------
;;; Householder QR with column pivoting

(defun reflect (vr vi v yr yi y count twice-inverse)
  "Apply I - TWICE-INVERSE v v* to the column of YR + i YI at Y."
  (multiple-value-bind (fr fi) (if vi
                                   (values (+ (dot vr v yr y count) (dot vi v yi y count))
                                           (- (dot vr v yi y count) (dot vi v yr y count)))
                                   (values (dot vr v yr y count) 0d0))
    (let ((fr (floored (* fr twice-inverse))) (fi (floored (* fi twice-inverse))))
      (subtract-multiple fr vr v yr y count)
      (when vi
        (subtract-multiple (- fi) vi v yr y count)
        (subtract-multiple fr vi v yi y count)
        (subtract-multiple fi vr v yi y count)))))

(defun pivoted-qr (re im m n)
  "Factor the M x N matrix, M >= N, in place: A P = Q R.  Returns the factor's
diagonal as two vectors, the scale of each reflection (zero for none), and the
order of the columns.  The reflections stay in the lower part, R above it."
  (let ((dr (make-parts n)) (di (make-parts n)) (scales (make-parts n)) (norms (make-parts n))
        (first-norms (make-parts n)) (order (make-array n)))
    (dotimes (j n)
      (setf (aref order j) j
            (aref norms j) (squared-norm re im (* j m) m)
            (aref first-norms j) (aref norms j)))
    (dotimes (k n)
      (let ((longest k))
        (loop for j from (1+ k) below n do (when (> (aref norms j) (aref norms longest)) (setf longest j)))
        (unless (= longest k)
          (rotatef (aref order k) (aref order longest))
          (rotatef (aref norms k) (aref norms longest))
          (rotatef (aref first-norms k) (aref first-norms longest))
          (dolist (x (list re im)) (when x (swap-columns x (* k m) (* longest m) m)))))
      (let* ((at (+ k (* k m))) (count (- m k))
             (norm (sqrt (squared-norm re im at count))))
        (unless (zerop norm)
          (let* ((xr (aref re at)) (xi (if im (aref im at) 0d0)) (size (modulus xr xi))
                 (cosine (if (zerop size) 1d0 (floored (/ xr size))))
                 (sine (if (zerop size) 0d0 (floored (/ xi size)))))
            (setf (aref dr k) (- (* cosine norm)) (aref di k) (- (* sine norm))
                  (aref re at) (* cosine (+ size norm))
                  (aref scales k) (/ (* norm (+ norm size))))
            (when im (setf (aref im at) (* sine (+ size norm))))
            (loop for j from (1+ k) below n
                  do (let ((to (+ k (* j m))))
                       (reflect re im at re im to count (aref scales k))
                       (let* ((top (modulus (aref re to) (if im (aref im to) 0d0)))
                              (left (- (aref norms j) (* top top))))
                         (setf (aref norms j)
                               (if (> left (* 1d-3 (aref first-norms j)))
                                   left
                                   (setf (aref first-norms j) (squared-norm re im (1+ to) (1- count))))))))))))
    (values dr di scales order)))

;;; ------------------------------------------------------------------
;;; The decomposition

(defun normalised (re im m n)
  "Divide each column by its norm, in place; a zero column becomes a unit vector
orthogonal to the others.  Returns the norms."
  (let ((norms (make-parts n)) (zeros '()))
    (dotimes (j n)
      (let ((norm (sqrt (squared-norm re im (* j m) m))))
        (setf (aref norms j) norm)
        (if (zerop norm)
            (push j zeros)
            (dotimes (i m)
              (setf (aref re (+ i (* j m))) (floored (/ (aref re (+ i (* j m))) norm)))
              (when im (setf (aref im (+ i (* j m))) (floored (/ (aref im (+ i (* j m))) norm))))))))
    ;; Take each missing vector from the axes, by Gram-Schmidt done twice.
    (let ((done (remove-if (lambda (j) (member j zeros)) (loop for j below n collect j))) (axis 0))
      (dolist (j zeros norms)
        (loop
          (dotimes (i m) (setf (aref re (+ i (* j m))) (if (= i axis) 1d0 0d0)))
          (when im (dotimes (i m) (setf (aref im (+ i (* j m))) 0d0)))
          (incf axis)
          (loop repeat 2 do (dolist (k done) (reflect re im (* k m) re im (* j m) m 1d0)))
          (let ((norm (sqrt (squared-norm re im (* j m) m))))
            (when (> norm 1d-1)
              (dotimes (i m)
                (setf (aref re (+ i (* j m))) (floored (/ (aref re (+ i (* j m))) norm)))
                (when im (setf (aref im (+ i (* j m))) (floored (/ (aref im (+ i (* j m))) norm)))))
              (push j done)
              (return))
            ;; Few axes are nearly in the span; sooner or later one is not.
            (when (>= axis m) (error "No axis is left."))))))))

(defun adjoint (re im m n)
  "The adjoint of the M x N matrix RE + i IM, as two vectors."
  (let ((ar (make-parts (* m n))) (ai (when im (make-parts (* m n)))))
    (dotimes (j n (values ar ai))
      (dotimes (i m)
        (setf (aref ar (+ j (* i n))) (aref re (+ i (* j m))))
        (when im (setf (aref ai (+ j (* i n))) (- (aref im (+ i (* j m))))))))))

(defun singular-values (re im m n &key (qr t) swap)
  "U, the singular values, V and the number of sweeps of the M x N matrix RE + i
IM: A = U S V*.  U is M x K and V N x K, for the smaller K of M and N.  The values
are not sorted."
  (if (< m n)
      (multiple-value-bind (ar ai) (adjoint re im m n)
        (multiple-value-bind (ur ui s vr vi sweeps) (singular-values ar ai n m :qr qr :swap swap)
          (values vr vi s ur ui sweeps)))
      (let* ((largest (max (reduce #'max re :key #'abs :initial-value 0d0)
                           (if im (reduce #'max im :key #'abs :initial-value 0d0) 0d0)))
             (exponent (if (zerop largest) 0 (nth-value 1 (decode-float largest)))))
        (flet ((scaled (x)
                 (let ((y (make-parts (length x))))
                   (dotimes (i (length x) y)
                     (let ((e (if (zerop (aref x i)) nil (nth-value 1 (decode-float (aref x i))))))
                       (setf (aref y i)
                             (if (or (null e) (<= (- e exponent) -400))
                                 0d0
                                 (let ((half (truncate exponent 2)))
                                   (scale-float (scale-float (aref x i) (- half)) (- half exponent)))))))))
               (unscaled (s) (map 'vector (lambda (x) (scale-float x exponent)) s)))
          (let ((re (scaled re)) (im (when im (scaled im))))
            (if (not qr)
                (multiple-value-bind (wr wi sweeps) (jacobi re im m n :swap swap)
                  (let ((s (normalised re im m n))) (values re im (unscaled s) wr wi sweeps)))
                (multiple-value-bind (dr di scales order) (pivoted-qr re im m n)
                  ;; The columns of L = R*.
                  (let ((lr (make-parts (* n n))) (li (when im (make-parts (* n n)))))
                    (dotimes (j n)
                      (setf (aref lr (+ j (* j n))) (floored (aref dr j)))
                      (when im (setf (aref li (+ j (* j n))) (floored (- (aref di j)))))
                      (loop for i from (1+ j) below n
                            do (setf (aref lr (+ i (* j n))) (aref re (+ j (* i m))))
                               (when im (setf (aref li (+ i (* j n))) (- (aref im (+ j (* i m))))))))
                    (multiple-value-bind (wr wi sweeps) (jacobi lr li n n :swap swap)
                      (let ((s (normalised lr li n n))
                            (ur (make-parts (* m n))) (ui (when im (make-parts (* m n))))
                            (vr (make-parts (* n n))) (vi (when im (make-parts (* n n)))))
                        (dotimes (j n)
                          (dotimes (i n)
                            (setf (aref ur (+ i (* j m))) (aref wr (+ i (* j n)))
                                  (aref vr (+ (aref order i) (* j n))) (aref lr (+ i (* j n))))
                            (when im
                              (setf (aref ui (+ i (* j m))) (aref wi (+ i (* j n)))
                                    (aref vi (+ (aref order i) (* j n))) (aref li (+ i (* j n))))))
                          (loop for k from (1- n) downto 0
                                do (unless (zerop (aref scales k))
                                     (reflect re im (+ k (* k m)) ur ui (+ k (* j m)) (- m k) (aref scales k)))))
                        (values ur ui (unscaled s) vr vi sweeps)))))))))))

;;; ------------------------------------------------------------------
;;; Matrices to try

(defun gaussian (prng)
  "A standard normal number."
  (* (sqrt (* -2 (log (- 1d0 (prng-float prng)))))
     (cos (* 2 (coerce pi 'double-float) (prng-float prng)))))

(defun random-parts (prng count)
  "COUNT normal numbers."
  (let ((x (make-parts count))) (dotimes (i count x) (setf (aref x i) (coerce (gaussian prng) 'double-float)))))

(defun orthonormal (prng m n complex)
  "An M x N matrix with orthonormal columns, by Gram-Schmidt done twice on
random columns, so not by the QR under test."
  (let ((re (random-parts prng (* m n))) (im (when complex (random-parts prng (* m n)))))
    (dotimes (j n (values re im))
      (loop repeat 2
            do (dotimes (k j) (reflect re im (* k m) re im (* j m) m 1d0))
               (let ((norm (sqrt (squared-norm re im (* j m) m))))
                 (dotimes (i m)
                   (setf (aref re (+ i (* j m))) (/ (aref re (+ i (* j m))) norm))
                   (when im (setf (aref im (+ i (* j m))) (/ (aref im (+ i (* j m))) norm)))))))))

(defun with-values (prng m n complex values)
  "An M x N matrix whose singular values are the list VALUES and zeros."
  (let ((k (length values)) (re (make-parts (* m n))) (im (when complex (make-parts (* m n)))))
    (multiple-value-bind (ur ui) (orthonormal prng m k complex)
      (multiple-value-bind (vr vi) (orthonormal prng n k complex)
        (loop
          for s in values for l from 0
          do (dotimes (j n)
               (dotimes (i m)
                 (let ((a (* s (aref ur (+ i (* l m))))) (c (aref vr (+ j (* l n)))))
                   (if complex
                       (let ((b (* s (aref ui (+ i (* l m))))) (d (aref vi (+ j (* l n)))))
                         (incf (aref re (+ i (* j m))) (+ (* a c) (* b d)))
                         (incf (aref im (+ i (* j m))) (- (* b c) (* a d))))
                       (incf (aref re (+ i (* j m))) (* a c)))))))))
    (values re im)))

(defun filled (m n function)
  "The real M x N matrix whose entry I, J is (FUNCTION I J)."
  (let ((re (make-parts (* m n))))
    (dotimes (j n re)
      (dotimes (i m) (setf (aref re (+ i (* j m))) (coerce (funcall function i j) 'double-float))))))

(defun scaled-columns (prng m n complex smallest)
  "Random columns whose sizes fall from 1 to SMALLEST."
  (let ((re (random-parts prng (* m n))) (im (when complex (random-parts prng (* m n)))))
    (dotimes (j n (values re im))
      (let ((size (expt smallest (/ (coerce j 'double-float) (max 1 (1- n))))))
        (dotimes (i m)
          (setf (aref re (+ i (* j m))) (* size (aref re (+ i (* j m)))))
          (when im (setf (aref im (+ i (* j m))) (* size (aref im (+ i (* j m)))))))))))

(defun families (n)
  "The families of notes/M1-PLAN.md, section 7, at size N: lists of a name, the
rows, the columns, a function of a generator and COMPLEX that makes the
matrix, and its singular values when they are known."
  (let ((half (max 1 (floor n 2))) (graded (loop for i below n collect (expt 10d0 (- (/ (* 12 i) n))))))
    (flet ((given (values) (lambda (prng complex) (with-values prng n n complex values)))
           (normal (m k) (lambda (prng complex)
                           (values (random-parts prng (* m k)) (when complex (random-parts prng (* m k))))))
           (sized (factor)
             (lambda (prng complex)
               (let ((re (random-parts prng (* n n))) (im (when complex (random-parts prng (* n n)))))
                 (dolist (x (list re im) (values re im))
                   (when x (map-into x (lambda (y) (* factor y)) x))))))
           (fixed (function)
             (lambda (prng complex)
               (declare (ignore prng))
               (let ((re (filled n n function))) (values re (when complex (make-parts (* n n))))))))
      (list (list "random" n n (normal n n))
            (list "random, tall" (* 6 n) n (normal (* 6 n) n))
            (list "random, wide" n (* 6 n) (normal n (* 6 n)))
            (list "graded values, 1 to 1e-12" n n (given graded) graded)
            (list "half rank" n n (given (loop repeat half collect 1d0)) (loop repeat half collect 1d0))
            (list "rank 1" n n (given '(3d0)) '(3d0))
            (list "all values tied" n n (given (loop repeat n collect 1d0)) (loop repeat n collect 1d0))
            (list "pairs tied" n n (given (loop for i below n collect (expt 0.5d0 (floor i 2))))
                  (loop for i below n collect (expt 0.5d0 (floor i 2))))
            (list "ties broken by 1e-15" n n (given (loop for i below n collect (- 1 (* i 1d-15))))
                  (loop for i below n collect (- 1 (* i 1d-15))))
            (list "zero" n n (fixed (constantly 0)) '())
            (list "diagonal" n n (fixed (lambda (i j) (if (= i j) (1+ i) 0))) (loop for i from n downto 1 collect (* 1d0 i)))
            (list "equal columns" n n (fixed (lambda (i j) (declare (ignore j)) (1+ i)))
                  (list (sqrt (* n (/ (* n (1+ n) (1+ (* 2 n))) 6d0)))))
            (list "ones on two diagonals" n n (fixed (lambda (i j) (if (<= 0 (- j i) 1) 1 0)))
                  (loop for k from 1 to n collect (* 2 (cos (/ (* k (coerce pi 'double-float)) (1+ (* 2 n)))))))
            (list "Hilbert" n n (fixed (lambda (i j) (/ (+ i j 1)))))
            (list "columns from 1 to 1e-12" n n (lambda (prng complex) (scaled-columns prng n n complex 1d-12)))
            (list "columns from 1 to 1e-300" n n (lambda (prng complex) (scaled-columns prng n n complex 1d-300)))
            (list "entries near 1e300" n n (sized 1d300))
            (list "entries near 1e-300" n n (sized 1d-300))))))

;;; ------------------------------------------------------------------
;;; Measuring

(defun rebuilding-error (re im m n ur ui s vr vi)
  "The Frobenius norm of A - U S V* over that of A, with A scaled first."
  (let* ((k (min m n)) (top (max 1d-307 (reduce #'max re :key #'abs) (if im (reduce #'max im :key #'abs) 0d0)))
         (error 0d0) (total 0d0) (tiny 1d-150))
    (flet ((add (x) (if (< (abs x) tiny) 0d0 (* x x))) (times (a b) (if (or (< (abs a) tiny) (< (abs b) tiny)) 0d0 (* a b))))
      (dotimes (j n)
        (dotimes (i m)
          (let* ((ar (/ (aref re (+ i (* j m))) top)) (ai (if im (/ (aref im (+ i (* j m))) top) 0d0)) (xr ar) (xi ai))
            (dotimes (l k)
              (let* ((size (/ (aref s l) top))
                     (a (times size (aref ur (+ i (* l m))))) (b (if im (times size (aref ui (+ i (* l m)))) 0d0))
                     (c (aref vr (+ j (* l n)))) (d (if im (aref vi (+ j (* l n))) 0d0)))
                (decf xr (+ (times a c) (times b d)))
                (decf xi (- (times b c) (times a d)))))
            (incf error (+ (add xr) (add xi)))
            (incf total (+ (add ar) (add ai)))))))
    (if (zerop total) (sqrt error) (sqrt (/ error total)))))

(defun orthogonality-error (re im m n)
  "The Frobenius norm of X*X - I, for the columns of X = RE + i IM."
  (let ((error 0d0))
    (dotimes (p n (sqrt error))
      (dotimes (q n)
        (multiple-value-bind (a b) (column-product re im (* p m) (* q m) m)
          (let ((a (if (= p q) (- a 1) a)))
            (dolist (x (list a b)) (when (> (abs x) 1d-100) (incf error (* x x))))))))))

(defun value-error (s known)
  "The largest distance of the sorted S from KNOWN and zeros, over the largest value."
  (let ((s (sort (copy-seq s) #'>)) (top (if known (reduce #'max known) 1d0)) (known (sort (copy-list known) #'>)))
    (/ (loop for x across s for k = (or (pop known) 0d0) maximize (abs (- x k))) top)))

(defun units (x n)
  "X in units of N 2^-53, as text."
  (format nil "~,2F" (/ x (* n +unit+))))

(defun measure (sizes)
  "Print, for every family, the worst of five matrices of each of SIZES, real
and complex.  Returns the largest number of sweeps and the largest error."
  (let ((most-sweeps 0) (worst 0d0))
    (format t "~&| Family | Sweeps with QR | Without | With QR, swapping | Rebuilding | Orthogonality | Values |~%")
    (format t "| --- | --- | --- | --- | --- | --- | --- |~%")
    (loop
      for at from 0 below (length (families 8))
      do (let ((sweeps (list 0 0 0)) (rebuild 0d0) (orthogonal 0d0) (off 0d0) (name nil) (known-p nil))
           (dolist (size sizes)
             (destructuring-bind (label m n make &optional (known nil given-p)) (nth at (families size))
               (setf name label known-p given-p)
               (loop
                 for seed from 1 to 5
                 do (dolist (complex '(nil t))
                      (multiple-value-bind (re im) (funcall make (make-prng (+ seed (* 1000 at) (* 100 size))) complex)
                        (loop
                          for (qr swap) in '((t nil) (nil nil) (t t)) for i from 0
                          do (multiple-value-bind (ur ui s vr vi count) (singular-values re im m n :qr qr :swap swap)
                               (setf (nth i sweeps) (max (nth i sweeps) (or count 99)))
                               (when (zerop i)
                                 (let ((big (max m n)) (k (min m n)))
                                   (setf rebuild (max rebuild (/ (rebuilding-error re im m n ur ui s vr vi) big))
                                         orthogonal (max orthogonal (/ (orthogonality-error ur ui m k) big)
                                                         (/ (orthogonality-error vr vi n k) big))
                                         off (if given-p (max off (/ (value-error s known) big)) 0d0)))))))))))
           (setf most-sweeps (max most-sweeps (first sweeps)) worst (max worst rebuild orthogonal off))
           (format t "| ~A | ~{~D | ~}~A | ~A | ~A |~%" name sweeps (units rebuild 1) (units orthogonal 1)
                   (if known-p (units off 1) "not known"))
           (finish-output)))
    (values most-sweeps (/ worst +unit+))))

(defun seconds (function)
  "The processor time of one call of FUNCTION, from enough calls to fill a
fifth of a second."
  (loop
    with start = (get-internal-run-time)
    for calls from 1
    do (funcall function)
       (let ((spent (- (get-internal-run-time) start)))
         (when (> spent (/ internal-time-units-per-second 5))
           (return (/ spent internal-time-units-per-second 1d0 calls))))))

(defun times (sizes)
  "Print the time of one decomposition of a random and of a graded N x N matrix."
  (format t "~&| Size | Matrix | Seconds with QR | Without | Sweeps with QR | Without |~%| --- | --- | --- | --- | --- | --- |~%")
  (dolist (n sizes)
    (dolist (name '("random" "graded values, 1 to 1e-12"))
      (dolist (complex '(nil t))
        (multiple-value-bind (re im) (funcall (fourth (find name (families n) :key #'first :test #'string=)) (make-prng n) complex)
          (flet ((try (qr) (singular-values re im n n :qr qr)))
            (format t "| ~D | ~A, ~:[real~;complex~] | ~,4F | ~,4F | ~D | ~D |~%" n name complex
                    (seconds (lambda () (try t))) (seconds (lambda () (try nil)))
                    (nth-value 5 (try t)) (nth-value 5 (try nil)))
            (finish-output)))))))

(defun underflow-behaviour ()
  "What the product of 1e-200 with itself does."
  (let ((x (list 1d-200)))
    (handler-case (format nil "gives ~A" (* (first x) (first x)))
      (error (condition) (format nil "signals ~A" (type-of condition))))))

(defun sizes-from (variable default)
  "The list of sizes in the environment VARIABLE, separated by commas, or DEFAULT."
  (let ((text (uiop:getenv variable)))
    (if (plusp (length text))
        (mapcar #'parse-integer (uiop:split-string text :separator ","))
        (if (null text) default '()))))

(format t "~&IMPLEMENTATION: ~A ~A~%" (lisp-implementation-type) (lisp-implementation-version))
(format t "Arrays asked for DOUBLE-FLOAT hold ~S, and for (COMPLEX DOUBLE-FLOAT), ~S.~%"
        (upgraded-array-element-type 'double-float) (upgraded-array-element-type '(complex double-float)))
(format t "The product of 1e-200 with itself ~A.~%" (underflow-behaviour))
;;; Trap underflow on SBCL while accuracy is measured, as CLISP and ABCL do.
#+sbcl (sb-int:set-floating-point-modes :traps '(:underflow :overflow :invalid :divide-by-zero))
(let ((sizes (sizes-from "FEASIBILITY_SIZES" '(8 16 32))))
  (when sizes
    (format t "~&~%Errors in units of N 2^-53, N the larger dimension; the worst over sizes ~{~D~^, ~}.~2%" sizes)
    (multiple-value-bind (sweeps worst) (measure sizes)
      (format t "~&~%Most sweeps with QR: ~D.  Largest error: ~,2F units.~%" sweeps worst))))
(let ((sizes (sizes-from "FEASIBILITY_TIMES" '(32))))
  (when sizes (terpri) (times sizes)))
(format t "~&FEASIBILITY-DONE~%")
(finish-output)
(uiop:quit 0)
