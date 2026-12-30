;;;; src/random.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Random numbers.  A source is a function of no arguments that returns a
;;;; double-float from 0 up to but not 1.  Anything that needs random numbers
;;;; takes one, and MAKE-RANDOM-SOURCE makes them from ISAAC-32 of CL-ISAAC, which
;;;; gives the same numbers for the same seed on every Lisp.

(in-package #:cl-dmrg/random)

(defconstant +seed-bits+ (* 32 254)
  "The number of bits that a seed can have.  Two more words of ISAAC's seed hold the
number of the run.")

(defun make-random-source (seed &key (run 0))
  "A function of no arguments that returns random double-floats above 0 and below 1,
each of 2^52 equally spaced values as likely as any other.

SEED, an integer from 0 and below 2^8128, and RUN, one from 0 and below 2^64, give a
sequence of their own, the same on every Lisp.  Sources with one seed and different
runs serve computations that are to be repeated apart from each other.  A source
changes with each call, so two threads shouldn't share one."
  (unless (typep seed `(unsigned-byte ,+seed-bits+))
    (argument-fail 'make-random-source 'seed seed "an integer from 0 and below 2^8128"))
  (unless (typep run '(unsigned-byte 64))
    (argument-fail 'make-random-source 'run run "an integer from 0 and below 2^64"))
  (let ((context (make-isaac-ctx)) (bits (logior seed (ash run +seed-bits+))))
    (dotimes (word 256)
      (setf (aref (isaac-ctx-randrsl context) word) (ldb (byte 32 (* 32 word)) bits)))
    (scramble context)
    (lambda ()
      ;; The upper 26 bits of two words, and a half so as never to give 0.
      (let* ((high (ash (rand32 context) -6)) (low (ash (rand32 context) -6)))
        (scale-float (+ (logior (ash high 26) low) 0.5d0) -52)))))

(defun check-source (operator source)
  "Signal ARGUMENT-ERROR from OPERATOR unless SOURCE is a function or names one."
  (unless (or (functionp source) (and source (symbolp source) (fboundp source)))
    (argument-fail operator 'source source "a function of no arguments")))

(defun next-number (operator source)
  "The next number from SOURCE, or ARGUMENT-ERROR from OPERATOR when it isn't one that
a source may give."
  (let ((number (funcall source)))
    ;; Not the type (DOUBLE-FLOAT 0 (1)), which ABCL 1.10.0 finds 0.5f0 to be of.
    (unless (and (typep number 'double-float) (<= 0 number) (< number 1))
      (argument-fail operator 'source number "a function that returns double-floats from 0 up to but not 1"))
    number))

(defun normal-deviate (operator source)
  "A random double-float with the mean 0 and the variance 1, from a normal distribution,
by G. E. P. Box and M. E. Muller's formula (Ann. Math. Stat. 29, 610, 1958)."
  ;; 1 less the number isn't 0, so it has a logarithm; and 0 less that isn't -0.0.
  (let ((radius (sqrt (* 2 (- 0d0 (log (- 1 (next-number operator source))))))))
    (* radius (cos (* 2 (coerce pi 'double-float) (next-number operator source))))))
