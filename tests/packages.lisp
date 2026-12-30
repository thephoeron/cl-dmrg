;;;; tests/packages.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defparameter *layers* '(#:cl-dmrg/conditions #:cl-dmrg/generic-interface #:cl-dmrg/tensors #:cl-dmrg/decompositions
                         #:cl-dmrg/random #:cl-dmrg/states)
  "The names of the public layers' packages.")

(defparameter *exported*
  '(accept-factors add amplitude argument-error argument-error-expected argument-error-name argument-error-value
    bond-dimensions complex-tensor conjugate-entries contract correlations decomposition dense-tensor dense-vector
    discarded-norm discarded-weight dmrg-condition dmrg-condition-operator dmrg-error draw-outcomes element
    entanglement-entropies entanglement-entropy expectation-value index index-dimension index-mismatch
    index-mismatch-actual index-mismatch-expected index-mismatch-index index-name index-p indices inner-product
    left-factor lq make-index make-matrix-product-state make-random-source make-tensor matrix-product-state
    matrix-product-state-from-vector matrix-product-state-p merge-indices move-centre no-convergence
    no-convergence-cosine no-convergence-sweeps norm normalize orthogonal-triangular orthogonality-centre out-of-range
    out-of-range-value permute-indices product-state qr random-matrix-product-state rank real-tensor recompose
    rename-indices right-factor scale schmidt-values singular-value-decomposition singular-values site-count
    site-dimensions site-tensor size split-index svd svd-split-tie-p svd-sweeps tensor tensor-p triangular-orthogonal
    truncate-bonds truncate-decomposition)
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
