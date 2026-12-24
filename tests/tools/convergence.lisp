;;;; tests/tools/convergence.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Decompose random small matrices of five kinds for a while, and print how
;;;; many there were, how many didn't converge in 30 sweeps, and the most sweeps
;;;; the others took.  Nothing proves that the rotations converge in rounded
;;;; arithmetic, so this looks for a matrix on which they don't, more often than
;;;; the test suite can.  Run it from any directory:
;;;;
;;;;   CONVERGENCE_SECONDS=60 sbcl --non-interactive --load tests/tools/convergence.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
      asdf:*central-registry*)
(uiop:symbol-call '#:ql '#:quickload "cl-dmrg/tests" :silent t)

(in-package #:cl-dmrg/tests)

(defun small-matrix (prng)
  "A random square matrix of 2 to 12 rows, real or complex, of one of five kinds:
plain, a third zeros, columns falling by 100, nearly all ones, or triangular."
  (let ((n (+ 2 (prng-below prng 11))) (complex (zerop (prng-below prng 2))) (kind (prng-below prng 5)))
    (flet ((part (i j)
             (let ((r (- (* 2 (prng-float prng)) 1d0)))
               (ecase kind
                 (0 r)
                 (1 (if (zerop (prng-below prng 3)) 0d0 r))
                 (2 (* r (expt 1d-2 j)))
                 (3 (+ 1 (* 1d-8 r)))
                 (4 (if (< i j) 0d0 r))))))
      (matrix-tensor (matrix-from n n (lambda (i j) (if complex (complex (part i j) (part i j)) (part i j)))) complex))))

(defun look-for-stubborn-matrices (seconds seed)
  "Decompose matrices drawn from SEED for SECONDS, and print what happened."
  (let ((prng (make-prng seed)) (count 0) (stuck 0) (most 0)
        (end (+ (get-internal-real-time) (* seconds internal-time-units-per-second))))
    (loop while (< (get-internal-real-time) end)
          do (incf count)
             (handler-case (setf most (max most (svd-sweeps (svd (small-matrix prng) '(row)))))
               (no-convergence () (incf stuck))))
    (format t "~&CONVERGENCE: seed ~D, ~D matrices, ~D not converged, most sweeps ~D~%" seed count stuck most)))

(look-for-stubborn-matrices (parse-integer (or (uiop:getenv "CONVERGENCE_SECONDS") "10"))
                            (parse-integer (or (uiop:getenv "CONVERGENCE_SEED") "1")))
