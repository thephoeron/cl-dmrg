;;;; tests/conditions.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defun signalled (type &rest arguments)
  "The condition of TYPE that ERROR signals for ARGUMENTS."
  (handler-case (apply #'error type arguments) (condition (c) c)))

(deftest hierarchy (:suite conditions :claim "Each condition is a DMRG-ERROR, and so an ERROR and a DMRG-CONDITION")
  (dolist (type '(argument-error index-mismatch out-of-range no-convergence))
    (expect (subtypep type 'dmrg-error) (format nil "~S" type))
    (expect (typep (make-condition type) 'dmrg-error) (format nil "an instance of ~S" type)))
  (expect (subtypep 'dmrg-error 'error))
  (expect (subtypep 'dmrg-error 'dmrg-condition))
  (expect (not (subtypep 'dmrg-condition 'error)) "the root is not an error"))

(deftest slots-and-reports (:suite conditions :claim "Each condition carries what it was given, and its report says it")
  (let ((c (signalled 'argument-error :operator 'contract :name 'over :value 5 :expected "a list")))
    (expect-equal '(contract over 5 "a list")
                  (list (dmrg-condition-operator c) (argument-error-name c) (argument-error-value c) (argument-error-expected c)))
    (expect (search "the argument OVER should be a list, but it is 5." (report-text c))))
  (let ((c (signalled 'index-mismatch :operator 'add :index "s" :expected 2 :actual 3)))
    (expect-equal '(add "s" 2 3)
                  (list (dmrg-condition-operator c) (index-mismatch-index c) (index-mismatch-expected c) (index-mismatch-actual c)))
    (expect (search "the index \"s\" should have dimension 2, but it has 3." (report-text c))))
  (let ((c (signalled 'out-of-range :operator 'norm :value 7)))
    (expect-equal '(norm 7) (list (dmrg-condition-operator c) (out-of-range-value c)))
    (expect (search "7 is not a finite double-float." (report-text c))))
  (let ((c (signalled 'out-of-range :value nil)))
    (expect-equal "the result is too large for a double-float." (report-text c)
                  :description "without an operator, nothing comes before it"))
  (let ((c (signalled 'no-convergence :operator 'svd :sweeps 1 :cosine 0.5d0)))
    (expect-equal '(svd 1 0.5d0) (list (dmrg-condition-operator c) (no-convergence-sweeps c) (no-convergence-cosine c)))
    (expect (search "no convergence in 1 sweep:" (report-text c))))
  (expect (search "in 2 sweeps:" (report-text (signalled 'no-convergence :sweeps 2 :cosine 0.5d0)))))

(deftest accept-factors-without-restart (:suite conditions :claim "ACCEPT-FACTORS returns NIL when there is no such restart, and otherwise invokes it")
  (expect-equal nil (accept-factors))
  (expect-equal nil (accept-factors (make-condition 'no-convergence :sweeps 1 :cosine 1d0)))
  (expect-equal :accepted (restart-case (progn (accept-factors) :returned) (accept-factors () (values :accepted)))))
