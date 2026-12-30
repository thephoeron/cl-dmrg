;;;; tests/tools/timing.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Time a contraction, QR and SVD of random tensors of bond dimension D and
;;;; physical dimension 2, the sizes of one step of two-site DMRG: the contraction
;;;; joins two D x 2 x D tensors, and the decompositions take the 2D x 2D result.
;;;; Prints processor seconds for one of each, as rows of a table.  Run it from any
;;;; directory:
;;;;
;;;;   TIMING_BONDS=16,32,64 sbcl --non-interactive --load tests/tools/timing.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
      asdf:*central-registry*)
(uiop:symbol-call '#:ql '#:quickload "cl-dmrg/tests" :silent t)

(in-package #:cl-dmrg/tests)

(defun seconds (function)
  "The processor seconds one call of FUNCTION takes, over enough calls to fill a
quarter of a second."
  (loop with start = (get-internal-run-time)
        for calls from 1
        do (funcall function)
           (let ((spent (/ (- (get-internal-run-time) start) internal-time-units-per-second)))
             (when (>= spent 1/4) (return (coerce (/ spent calls) 'double-float))))))

(defun time-bond (bond complex)
  "Print the row of the table for BOND."
  (let* ((prng (make-prng 1)) (a (random-tensor prng (list (list 'l bond) '(s 2) (list 'm bond)) complex))
         (b (random-tensor prng (list (list 'm bond) '(u 2) (list 'r bond)) complex)) (both (contract a b)))
    (format t "~&| ~D | ~:[real~;complex~]~{ | ~,5F~} |~%" bond complex
            (list (seconds (lambda () (contract a b))) (seconds (lambda () (qr both '(l s)))) (seconds (lambda () (svd both '(l s))))))
    (finish-output)))

(format t "~&IMPLEMENTATION: ~A ~A~%" (lisp-implementation-type) (lisp-implementation-version))
(format t "| Bond | Numbers | contract | qr | svd |~%| --- | --- | --- | --- | --- |~%")
(dolist (bond (mapcar #'parse-integer (uiop:split-string (or (uiop:getenv "TIMING_BONDS") "8,16,32") :separator ",")))
  (dolist (complex '(nil t)) (time-bond bond complex)))
(format t "TIMING-DONE~%")
