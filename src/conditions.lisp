;;;; src/conditions.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The conditions.  Each names the exported operator that signalled it.
;;;;
;;;;   dmrg-condition
;;;;     dmrg-error
;;;;       argument-error    an argument of the wrong type or value
;;;;       index-mismatch    two dimensions that should agree and don't
;;;;       out-of-range      a number no finite double-float can hold
;;;;       no-convergence    too few sweeps; offers the restart ACCEPT-FACTORS

(in-package #:cl-dmrg/conditions)

(define-condition dmrg-condition (condition)
  ((operator :initarg :operator :initform nil :reader dmrg-condition-operator
             :documentation "The exported operator that signalled the condition, or NIL."))
  (:documentation "The root of every condition cl-dmrg signals."))

(define-condition dmrg-error (dmrg-condition error)
  ()
  (:documentation "The root of the errors cl-dmrg signals."))

(defun report (condition stream control &rest arguments)
  "Write CONDITION's operator, when it is known, then CONTROL with ARGUMENTS."
  (format stream "~@[~S: ~]~?" (dmrg-condition-operator condition) control arguments))

(define-condition argument-error (dmrg-error)
  ((name :initarg :name :reader argument-error-name
         :documentation "The name of the argument.")
   (value :initarg :value :reader argument-error-value
          :documentation "The value given.")
   (expected :initarg :expected :reader argument-error-expected
             :documentation "What was expected, in words."))
  (:report (lambda (condition stream)
             (report condition stream "the argument ~A should be ~A, but it is ~S."
                     (argument-error-name condition) (argument-error-expected condition)
                     (argument-error-value condition))))
  (:documentation "Signalled when an operator can't accept an argument."))

(define-condition index-mismatch (dmrg-error)
  ((index :initarg :index :reader index-mismatch-index
          :documentation "The name of the index.")
   (expected :initarg :expected :reader index-mismatch-expected
             :documentation "The dimension needed.")
   (actual :initarg :actual :reader index-mismatch-actual
           :documentation "The dimension found."))
  (:report (lambda (condition stream)
             (report condition stream "the index ~S should have dimension ~D, but it has ~D."
                     (index-mismatch-index condition) (index-mismatch-expected condition)
                     (index-mismatch-actual condition))))
  (:documentation "Signalled when an index doesn't have the dimension an operation needs, as
when two tensors share a name but not its dimension."))

(define-condition out-of-range (dmrg-error)
  ((value :initarg :value :reader out-of-range-value
          :documentation "The number, or NIL when it was a result that can't be written."))
  (:report (lambda (condition stream)
             (if (out-of-range-value condition)
                 ;; A NaN or an infinity may have no printed form.
                 (report condition stream "~A is not a finite double-float."
                         (or (ignore-errors (princ-to-string (out-of-range-value condition)))
                             "the number"))
                 (report condition stream "the result is too large for a double-float."))))
  (:documentation "Signalled for a number given that is NaN, infinite or too large for a
double-float, and for a result that would be."))

(define-condition no-convergence (dmrg-error)
  ((sweeps :initarg :sweeps :reader no-convergence-sweeps
           :documentation "The number of sweeps made.")
   (cosine :initarg :cosine :reader no-convergence-cosine
           :documentation "The largest cosine, in the last sweep, of the angle between two
columns that should be orthogonal."))
  (:report (lambda (condition stream)
             (report condition stream "no convergence in ~D sweep~:P: two columns still have a cosine of ~,2E."
                     (no-convergence-sweeps condition) (no-convergence-cosine condition))))
  (:documentation "Signalled when a singular value decomposition reaches its limit of sweeps.
The restart ACCEPT-FACTORS returns the factors as they are."))

(defun accept-factors (&optional condition)
  "Invoke the restart ACCEPT-FACTORS, which goes with CONDITION when it is
given: use the factors of a decomposition that didn't converge.  They still
rebuild the tensor, but one of them may not have orthonormal columns.  Returns
NIL when there is no such restart."
  (let ((restart (find-restart 'accept-factors condition)))
    (when restart (invoke-restart restart))))

(defun argument-fail (operator name value expected)
  "Signal ARGUMENT-ERROR from OPERATOR about the argument NAME."
  (error 'argument-error :operator operator :name name :value value :expected expected))

(defun range-fail (operator &optional value)
  "Signal OUT-OF-RANGE from OPERATOR, about VALUE or about a result."
  (error 'out-of-range :operator operator :value value))
