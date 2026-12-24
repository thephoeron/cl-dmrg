;;;; tests/packages.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defparameter *layers* '(#:cl-dmrg/conditions #:cl-dmrg/generic-interface #:cl-dmrg/tensors #:cl-dmrg/decompositions)
  "The names of the public layers' packages.")

(defparameter *exported*
  '(accept-factors add argument-error argument-error-expected argument-error-name argument-error-value complex-tensor
    conjugate-entries contract decomposition dense-tensor discarded-norm discarded-weight dmrg-condition
    dmrg-condition-operator dmrg-error element index index-dimension index-mismatch index-mismatch-actual
    index-mismatch-expected index-mismatch-index index-name index-p indices inner-product left-factor lq make-index
    make-tensor merge-indices no-convergence no-convergence-cosine no-convergence-sweeps norm orthogonal-triangular
    out-of-range out-of-range-value permute-indices qr rank real-tensor recompose rename-indices right-factor scale
    singular-value-decomposition singular-values size split-index svd svd-split-tie-p svd-sweeps tensor tensor-p
    triangular-orthogonal truncate-decomposition)
  "Every symbol that CL-DMRG exports.")

(defun external-symbols (package)
  "The external symbols of PACKAGE."
  (let ((symbols '())) (do-external-symbols (symbol package symbols) (push symbol symbols))))

(deftest exports (:suite packages :claim "CL-DMRG exports the symbols its layers export and no others, and they are the ones listed")
  (let ((ours (external-symbols '#:cl-dmrg)) (theirs (loop for layer in *layers* append (external-symbols layer))))
    (expect-equal (length theirs) (length (remove-duplicates theirs)) :description "no two layers export one symbol")
    (expect-equal '() (set-exclusive-or ours theirs))
    (expect-equal '() (set-exclusive-or ours *exported*))))

(deftest docstrings (:suite packages :claim "Every package has a docstring, and so has everything an exported symbol names")
  (dolist (package (list* '#:cl-dmrg '#:cl-dmrg/arithmetic *layers*))
    (expect (stringp (documentation (find-package package) t)) (format nil "the package ~A" package)))
  (dolist (symbol (external-symbols '#:cl-dmrg))
    (expect (or (fboundp symbol) (find-class symbol nil)) (format nil "~S names something" symbol))
    ;; A slot's reader is documented by its slot, not by itself.
    (when (and (fboundp symbol) (not (slot-reader-p symbol)))
      (expect (stringp (documentation symbol 'function)) (format nil "the function ~S" symbol)))
    (when (find-class symbol nil)
      (expect (stringp (documentation symbol 'type)) (format nil "the class ~S" symbol)))))

(defun slot-reader-p (symbol)
  "True when SYMBOL names a reader that a class or a condition made for a slot."
  (member symbol '(argument-error-expected argument-error-name argument-error-value dmrg-condition-operator index-dimension
                   index-mismatch-actual index-mismatch-expected index-mismatch-index index-name no-convergence-cosine
                   no-convergence-sweeps out-of-range-value svd-split-tie-p svd-sweeps)))
