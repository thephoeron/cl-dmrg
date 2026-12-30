;;;; tests/random.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defun isaac-number (seed run)
  "The first number that a source with SEED and RUN should give, as a rational, from
the words of ISAAC-32."
  (let ((context (isaac:make-isaac-ctx)))
    (dotimes (i 254) (setf (aref (isaac:isaac-ctx-randrsl context) i) (ldb (byte 32 (* 32 i)) seed)))
    (dotimes (i 2) (setf (aref (isaac:isaac-ctx-randrsl context) (+ 254 i)) (ldb (byte 32 (* 32 i)) run)))
    (isaac:scramble context)
    (let* ((high (floor (isaac:rand32 context) 64)) (low (floor (isaac:rand32 context) 64)))
      (/ (+ (* high (expt 2 26)) low 1/2) (expt 2 52)))))

(deftest sources-known (:suite random-numbers :claim "A source gives the words of ISAAC-32 for its seed and run, as numbers between 0 and 1, and the same again for the same ones")
  (loop for (seed run) in `((0 0) (42 0) (42 1) (,(1- (expt 2 8128)) ,(1- (expt 2 64))) (,(expt 3 5000) 7))
        do (expect-equal (isaac-number seed run) (rational (funcall (make-random-source seed :run run)))
                         :description (format nil "a seed of ~D bits, run ~D" (integer-length seed) run)))
  (flet ((numbers (&rest arguments) (let ((source (apply #'make-random-source arguments))) (loop repeat 1000 collect (funcall source)))))
    (let ((numbers (numbers 5)))
      (expect-equal numbers (numbers 5))
      (expect-equal numbers (numbers 5 :run 0) :description "the run is 0 by default")
      (expect-equal 1000 (length (remove-duplicates numbers)))
      (expect (every (lambda (x) (and (typep x 'double-float) (< 0 x 1))) numbers))
      (expect (< 0.45d0 (/ (reduce #'+ numbers) 1000) 0.55d0) "their mean is near 1/2"))))

(deftest source-errors (:suite random-numbers :claim "A source needs a seed and a run in range, and what is used as one must be a function that returns numbers from 0 to 1")
  (dolist (bad (list -1 1.0 nil (expt 2 8128))) (expect-argument-error (seed make-random-source) (make-random-source bad)))
  (dolist (bad (list -1 1.0 nil (expt 2 64))) (expect-argument-error (run make-random-source) (make-random-source 1 :run bad)))
  (let ((state (product-state '((1 1)))))
    (dolist (bad (list 5 nil "x" 'no-such-function))
      (expect-argument-error (source draw-outcomes) (draw-outcomes state 1 bad))
      (expect-argument-error (source random-matrix-product-state) (random-matrix-product-state '(2) 1 bad)))
    (dolist (bad (list 1d0 -1d-300 1 0 1/2 0.5f0 nil))
      (expect-argument-error (source draw-outcomes) (draw-outcomes state 1 (constantly bad)))
      (expect-argument-error (source random-matrix-product-state) (random-matrix-product-state '(2) 1 (constantly bad))))
    (expect-equal '(0) (coerce (first (draw-outcomes state 1 'always-zero)) 'list) :description "a function's name will do")))

(defun always-zero ()
  "The least number that a source may give."
  0d0)
