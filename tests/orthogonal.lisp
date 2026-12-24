;;;; tests/orthogonal.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defun triangular-p (matrix)
  "True when MATRIX is exactly zero below its diagonal, and has no negative or
complex number on it."
  (loop for i below (array-dimension matrix 0)
        always (loop for j below (min i (array-dimension matrix 1)) always (zerop (aref matrix i j)))
        always (or (>= i (array-dimension matrix 1))
                   (let ((x (aref matrix i i))) (and (realp x) (>= x 0))))))

(defun check-qr (tensor left)
  "Expect QR and LQ of TENSOR, with rows LEFT, to have the properties they claim."
  (let* ((right (set-difference* (names-of tensor) left)) (a (as-matrix tensor left right)) (whole (square-sum a))
         (m (array-dimension a 0)) (n (array-dimension a 1)) (most (max m n)))
    (let* ((qr (with-strict-floats (qr tensor left)))
           (q (as-matrix (left-factor qr) left '(:bond))) (r (as-matrix (right-factor qr) '(:bond) right)))
      (expect-equal (append left '(:bond)) (names-of (left-factor qr)))
      (expect-equal (cons :bond right) (names-of (right-factor qr)))
      (expect-equal (min m n) (dimension-of (left-factor qr) :bond))
      (expect (orthonormal-columns-p q most) "Q has orthonormal columns")
      (expect (triangular-p r) "R is upper triangular, with no negative number on its diagonal")
      (expect (small-p (minus a (times q r)) whole most) "Q R is the matrix")
      (expect (small-p (minus a (as-matrix (with-strict-floats (recompose qr)) left right)) whole most) "and RECOMPOSE gives it"))
    (let* ((lq (with-strict-floats (lq tensor left)))
           (l (as-matrix (left-factor lq) left '(:bond))) (q (as-matrix (right-factor lq) '(:bond) right)))
      (expect-equal (append left '(:bond)) (names-of (left-factor lq)))
      (expect-equal (cons :bond right) (names-of (right-factor lq)))
      (expect-equal (min m n) (dimension-of (right-factor lq) :bond))
      (expect (orthonormal-columns-p (star q) most) "Q has orthonormal rows")
      (expect (triangular-p (star l)) "L is lower triangular, with no negative number on its diagonal")
      (expect (small-p (minus a (times l q)) whole most) "L Q is the matrix")
      (expect (small-p (minus a (as-matrix (with-strict-floats (recompose lq)) left right)) whole most) "and RECOMPOSE gives it"))))

(defparameter *shapes* '((1 1) (1 5) (5 1) (4 4) (6 3) (3 6))
  "Numbers of rows and columns that every kind of matrix is tried with.")

(deftest qr-of-every-kind (:suite orthogonal :claim "QR and LQ hold for every kind of matrix, real and complex, wide, tall and square")
  (loop for (family) in *families* for seed from 1
        do (loop for (m n) in *shapes*
                 do (check-qr (family-matrix family m n nil seed) '(row))
                    (check-qr (family-matrix family m n t seed) '(row)))))

(deftest qr-properties (:suite orthogonal :trials 150 :evidence (:max-failure-rate 1/50)
                        :claim "QR and LQ rebuild a matrix from an orthonormal factor and a triangular one, for sizes from 1 to 9")
  (with-factors ((family (families)) (m (integers 1 9)) (n (integers 1 9)) (complex (booleans)) (seed (seeds)))
    (check-qr (family-matrix family m n complex seed) '(row))))

(deftest qr-of-tensors (:suite orthogonal :trials 60 :evidence (:max-failure-rate 1/15)
                        :claim "QR and LQ take any of a tensor's indices, in any order, as the rows, none and all of them included")
  (with-factors ((rank (integers 0 4)) (seed (seeds)))
    (let* ((prng (make-prng seed)) (indices (loop repeat rank for name in *names* collect (list name (1+ (prng-below prng 3)))))
           (left (subseq (shuffled prng (mapcar #'first indices)) 0 (prng-below prng (1+ rank)))))
      (check-qr (random-tensor prng indices) left))))

(deftest qr-long (:suite orthogonal :claim "QR and LQ hold for long thin matrices")
  (dolist (complex '(nil t))
    (check-qr (family-matrix :random 200 2 complex 5) '(row))
    (check-qr (family-matrix :random 2 200 complex 6) '(row))))

(deftest qr-known (:suite orthogonal :claim "QR of a known matrix, and the names, printing and types of the results")
  (let* ((tensor (make-tensor '((row 2) (column 2)) :initial-contents '((3 1) (4 2)))) (qr (qr tensor '(row) :bond '(cut 1)))
         (r (right-factor qr)))
    (flet ((near (x y) (< (abs (- x y)) 1d-14)))
      (expect (near 5d0 (element r 0 0)))
      (expect (near 11/5 (element r 0 1)))
      (expect (near 2/5 (element r 1 1)))
      (expect (near 3/5 (element (left-factor qr) 0 0))))
    (expect-equal '(row (cut 1)) (names-of (left-factor qr)))
    (expect-equal '((cut 1) column) (names-of r))
    (expect-equal '(row column) (names-of (recompose qr)))
    (expect-equal '(t nil t) (list (typep qr 'orthogonal-triangular) (typep qr 'triangular-orthogonal) (typep qr 'decomposition)))
    (expect (typep (lq tensor '(row)) 'triangular-orthogonal))
    (expect (search "2" (prin1-to-string qr)) "it prints with its bond")
    (expect-equal '(real-tensor real-tensor) (mapcar #'type-of (list (left-factor qr) r)))))

(deftest qr-errors (:suite orthogonal :claim "QR and LQ reject unknown and repeated names, a bond the tensor has, and results too large")
  (let ((a (make-tensor '((i 2) (j 2)))))
    (dolist (bad '(i (z) (i i) (i . j)))
      (expect-argument-error (left qr) (qr a bad))
      (expect-argument-error (left lq) (lq a bad)))
    (expect-argument-error (bond qr) (qr a '(i) :bond 'j))
    (expect-argument-error (bond lq) (lq a '(i) :bond 'i)))
  (let ((large (make-tensor '((i 4) (j 4)) :initial-element most-positive-double-float)))
    (expect-out-of-range qr (qr large '(i)))
    (expect-out-of-range lq (lq large '(i)))))
