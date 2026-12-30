;;;; tests/suite.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The suites, and what several test files use.

(in-package #:cl-dmrg/tests)

(defsuite all :documentation "Every test of cl-dmrg.")
(defsuite conditions :parent all :documentation "The conditions.")
(defsuite tensors :parent all :documentation "Indices, tensors and their operations.")
(defsuite orthogonal :parent all :documentation "QR and LQ decompositions.")
(defsuite singular-values :parent all :documentation "Singular value decompositions and truncation.")
(defsuite random-numbers :parent all :documentation "Sources of random numbers.")
(defsuite states :parent all :documentation "Matrix product states and their canonical forms.")
(defsuite measurements :parent all :documentation "What a state says: overlaps, means and entanglement.")
(defsuite sampling :parent all :documentation "Drawing outcomes.")
(defsuite packages :parent all :documentation "The packages and what they export.")

(defmacro with-strict-floats (&body body)
  "Run BODY with floating-point underflow, overflow and invalid operations
signalled, as CLISP does.  On SBCL the traps are set for BODY and restored after
it; elsewhere BODY runs with the implementation's own."
  #+sbcl `(let ((modes (sb-int:get-floating-point-modes)))
            (unwind-protect
                 (progn (sb-int:set-floating-point-modes :traps '(:underflow :overflow :invalid :divide-by-zero))
                        ,@body)
              (apply #'sb-int:set-floating-point-modes modes)))
  #-sbcl `(progn ,@body))

(defmacro with-quiet-floats (&body body)
  "Run BODY with no floating-point trap on SBCL, so that an overflow gives an
infinity, as it does on ABCL."
  #+sbcl `(let ((modes (sb-int:get-floating-point-modes)))
            (unwind-protect (progn (sb-int:set-floating-point-modes :traps '()) ,@body)
              (apply #'sb-int:set-floating-point-modes modes)))
  #-sbcl `(progn ,@body))

(defmacro expect-argument-error ((name operator) form)
  "Expect FORM to signal ARGUMENT-ERROR about the argument NAME, from OPERATOR."
  `(expect-equal '(,(symbol-name name) ,operator)
                 (handler-case (progn ,form :no-error)
                   (argument-error (c) (list (symbol-name (argument-error-name c)) (dmrg-condition-operator c))))
                 :description ,(format nil "~S signals ARGUMENT-ERROR about ~S" form name)))

(defmacro expect-out-of-range (operator form)
  "Expect FORM to signal OUT-OF-RANGE from OPERATOR, whether overflow is trapped or
not."
  `(progn
     (expect-equal ',operator (with-strict-floats
                                (handler-case (progn ,form :no-error) (out-of-range (c) (dmrg-condition-operator c))))
                   :description ,(format nil "~S signals OUT-OF-RANGE" form))
     (expect-equal ',operator (with-quiet-floats
                                (handler-case (progn ,form :no-error) (out-of-range (c) (dmrg-condition-operator c))))
                   :description ,(format nil "~S signals OUT-OF-RANGE without traps" form))))

(defun seeds ()
  "Seeds, so that a test can draw many numbers from one factor."
  (integers 0 (1- (expt 2 62))))

(defun families ()
  "The names of the kinds of matrix."
  (one-of (mapcar #'first *families*)))

(defparameter *names* '(a "b" (bond 1) 4 #\e)
  "Names of several types, for indices.")

(defun shuffled (prng list)
  "LIST in a random order."
  (let ((v (coerce list 'vector)))
    (setf v (copy-seq v))
    (loop for i from (1- (length v)) downto 1 do (rotatef (aref v i) (aref v (prng-below prng (1+ i)))))
    (coerce v 'list)))

(defun random-tensor (prng indices &optional (complex (zerop (prng-below prng 2))))
  "A tensor of random numbers with INDICES, lists of a name and a dimension."
  (let ((tensor (make-tensor indices :element-type (if complex '(complex double-float) 'double-float))))
    (dolist (subscripts (all-subscripts (mapcar #'second indices)) tensor)
      (setf (apply #'element tensor subscripts) (random-number prng complex)))))

(defun same-tensor-p (a b)
  "True when A and B have the same indices, in order, and equal entries."
  (and (equal (names-of a) (names-of b)) (equal (dimensions-of a) (dimensions-of b)) (eq (type-of a) (type-of b))
       (every (lambda (subscripts) (= (apply #'element a subscripts) (apply #'element b subscripts)))
              (all-subscripts (dimensions-of a)))))

(defun report-text (condition)
  "What CONDITION's report says, on one line."
  (let ((*print-pretty* nil) (*print-case* :upcase)) (princ-to-string condition)))
