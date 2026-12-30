;;;; tests/tools/states.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Measure matrix product states: first the largest errors on random small
;;;; chains, against exact sums, in the units that the tests' tolerance has; then
;;;; the time that operations take on long chains.  Run it from any directory:
;;;;
;;;;   STATE_TRIALS=500 STATE_SITES=100 STATE_BONDS=16,32 sbcl --non-interactive --load tests/tools/states.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
      asdf:*central-registry*)
(uiop:symbol-call '#:ql '#:quickload "cl-dmrg/tests" :silent t)

(in-package #:cl-dmrg/tests)

(defun setting (name default)
  "The positive integers, separated by commas, in the environment variable NAME, or in
the string DEFAULT."
  (mapcar #'parse-integer (uiop:split-string (or (uiop:getenv name) default) :separator ",")))

;;; ------------------------------------------------------------------
;;; Errors

(defvar *worst* '() "The largest error of each kind met so far, as an association list.")

(defun note-error (kind error size)
  "Note an ERROR of KIND, relative to the state, in units of SIZE 2^-53."
  (let ((units (/ error size (expt 2d0 -53))) (entry (or (assoc kind *worst*) (first (push (cons kind 0d0) *worst*)))))
    (setf (cdr entry) (max (cdr entry) units))))

(defun measure-errors (seed)
  "Note the errors of the operations on one random state."
  (let* ((prng (make-prng seed)) (sites (1+ (prng-below prng 6))) (complex (zerop (prng-below prng 2)))
         (dimensions (some-dimensions prng sites)) (tensors (some-tensors prng dimensions 6 complex)) (given (exact-vector tensors))
         (state (make-matrix-product-state tensors)) (column (exact-state state)) (size (chain-size state)))
    (unless (zerop (norm state))
      (flet ((distance (a b) (relative-size (minus a b) b)))
        (note-error "from tensors" (distance column given) size)
        (note-error "moving the centre" (distance (exact-state (move-centre state (1- sites))) column) size)
        (dolist (bond '(1 2 4))
          (multiple-value-bind (result lost) (truncate-bonds state :maximum-bond bond)
            ;; Compared as norms, since the square of a small one is lost in rounding.
            (note-error "share lost" (abs (- (distance (exact-state result) column) (sqrt lost))) size)))
        (let ((dense (dense-vector state)))
          (note-error "to a dense vector" (distance (exact-column dense) column) size)
          (note-error "from a dense vector"
                      (distance (exact-state (matrix-product-state-from-vector dense dimensions :maximum-discarded-weight nil)) (exact-column dense))
                      size))
        (let ((other (make-matrix-product-state (some-tensors prng dimensions 4 complex))))
          (unless (zerop (norm other))
            (note-error "overlap" (/ (abs (- (inner-product state other)
                                             (signed-quotient (exact-product column (exact-state other)) (ash 1 (* 2 sites +units+)))))
                                     (norm state) (norm other))
                        (max size (chain-size other)))))
        (let* ((site (prng-below prng sites)) (operators (list (list site (some-operator prng (nth site dimensions) complex))))
               (whole (operator-size (second (first operators)))))
          (unless (zerop whole)
            (note-error "mean" (/ (abs (- (expectation-value state operators) (exact-mean operators dimensions column))) whole) size)))))))

(defun measure-drift ()
  "Note how far the norm and the vector go in 100 journeys there and back."
  (let* ((state (random-matrix-product-state (make-list 20 :initial-element 2) 8 (make-random-source 1))) (moved state))
    (loop repeat 100 do (setf moved (move-centre (move-centre moved 19) 0)))
    (format t "| 100 journeys of the centre over 20 sites, bond 8 | norm off by ~,1E, overlap by ~,1E |~%"
            (abs (- (norm moved) 1)) (abs (- (inner-product state moved) 1)))))

;;; ------------------------------------------------------------------
;;; Times

(defun seconds-of (function)
  "The processor seconds one call of FUNCTION takes, over enough calls to fill a
quarter of a second."
  (loop with start = (get-internal-run-time)
        for calls from 1
        do (funcall function)
           (let ((spent (/ (- (get-internal-run-time) start) internal-time-units-per-second)))
             (when (>= spent 1/4) (return (coerce (/ spent calls) 'double-float))))))

(defun time-states (sites bond)
  "Print the row of the table for complex states of SITES sites with BOND."
  (let* ((dimensions (make-list sites :initial-element 2)) (source (make-random-source 1))
         (a (random-matrix-product-state dimensions bond source)) (b (random-matrix-product-state dimensions bond source)))
    (format t "| ~D |~{ ~,4F |~}~%" bond
            (mapcar #'seconds-of
                    (list (lambda () (random-matrix-product-state dimensions bond source))
                          (lambda () (inner-product a b))
                          (lambda () (move-centre a (1- sites)))
                          (lambda () (truncate-bonds a :maximum-bond (ceiling bond 2)))
                          (lambda () (entanglement-entropies a))
                          (lambda () (draw-outcomes a 10 source)))))
    (finish-output)))

(format t "~&IMPLEMENTATION: ~A ~A~%" (lisp-implementation-type) (lisp-implementation-version))
(let ((trials (first (setting "STATE_TRIALS" "200"))))
  (loop for seed from 1 to trials do (measure-errors seed))
  (format t "| Error, largest of ~D states | Units of size 2^-53 |~%| --- | --- |~%~:{| ~A | ~,2F |~%~}" trials
          (loop for (kind . units) in (reverse *worst*) collect (list kind units)))
  (measure-drift)
  (finish-output))
(let ((sites (first (setting "STATE_SITES" "100"))))
  (format t "~D sites of dimension 2, complex, processor seconds~%| Bond | random | overlap | centre | truncate | entropies | 10 outcomes |~%" sites)
  (dolist (bond (setting "STATE_BONDS" "8,16")) (time-states sites bond)))
(format t "STATES-DONE~%")
