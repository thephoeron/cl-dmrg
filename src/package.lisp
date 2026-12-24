;;;; src/package.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The packages of cl-dmrg.  CL-DMRG/GENERIC-INTERFACE holds the generic
;;;; functions, so that each later class of object, a matrix product state for
;;;; one, can add methods to them.  Each layer has a package of its own for its
;;;; classes and constructors.  CL-DMRG exports what the public layers export
;;;; (src/cl-dmrg.lisp).  CL-DMRG/ARITHMETIC is internal to the library.
;;;;
;;;; Each package gets its docstring from SETF DOCUMENTATION, because some
;;;; versions of ABCL drop DEFPACKAGE's :DOCUMENTATION option.

(in-package #:cl-user)

(defpackage #:cl-dmrg/conditions
  (:use #:cl)
  ;; Shared with the other layers, and not part of the interface.
  (:intern #:argument-fail
           #:range-fail)
  (:export #:dmrg-condition
           #:dmrg-condition-operator
           #:dmrg-error
           #:argument-error
           #:argument-error-name
           #:argument-error-value
           #:argument-error-expected
           #:index-mismatch
           #:index-mismatch-index
           #:index-mismatch-expected
           #:index-mismatch-actual
           #:out-of-range
           #:out-of-range-value
           #:no-convergence
           #:no-convergence-sweeps
           #:no-convergence-cosine
           #:accept-factors))
(setf (documentation (find-package '#:cl-dmrg/conditions) t)
      "The conditions cl-dmrg signals, and the restart it offers.")

(defpackage #:cl-dmrg/generic-interface
  (:use #:cl)
  (:import-from #:cl-dmrg/conditions
                #:argument-fail)
  (:export #:indices
           #:rank
           #:size
           #:element
           #:norm
           #:inner-product
           #:scale
           #:add
           #:conjugate-entries
           #:contract
           #:permute-indices
           #:rename-indices
           #:merge-indices
           #:split-index
           #:qr
           #:lq
           #:svd
           #:truncate-decomposition
           #:recompose
           #:left-factor
           #:right-factor
           #:singular-values
           #:discarded-weight
           #:discarded-norm))
(setf (documentation (find-package '#:cl-dmrg/generic-interface) t)
      "The generic functions of cl-dmrg, whose methods each layer defines.")

(defpackage #:cl-dmrg/arithmetic
  (:use #:cl)
  (:export #:parts
           #:offset
           #:make-parts
           #:+unit+
           #:finite-double
           #:floored
           #:modulus
           #:dot
           #:column-product
           #:squared-norm
           #:subtract-multiple
           #:subtract-complex-multiple
           #:rotate
           #:turn-phase
           #:swap-columns
           #:divide-column
           #:multiply-matrices
           #:largest-exponent
           #:gathered
           #:rescale
           #:scaled-back))
(setf (documentation (find-package '#:cl-dmrg/arithmetic) t)
      "Loops over vectors of double-floats that keep every product in range.
Internal to the library.")

(defpackage #:cl-dmrg/tensors
  (:use #:cl #:cl-dmrg/conditions #:cl-dmrg/generic-interface)
  (:import-from #:cl-dmrg/conditions
                #:argument-fail
                #:range-fail)
  (:import-from #:cl-dmrg/arithmetic
                #:parts
                #:make-parts
                #:finite-double
                #:column-product
                #:multiply-matrices
                #:largest-exponent
                #:gathered
                #:rescale
                #:scaled-back)
  ;; Shared with the decompositions, and not part of the interface.
  (:intern #:tensor-parts
           #:dense-tensor-from
           #:check-tensor
           #:find-index
           #:names
           #:dimensions
           #:check-names
           #:check-new-names)
  (:export #:index
           #:make-index
           #:index-p
           #:index-name
           #:index-dimension
           #:tensor
           #:dense-tensor
           #:real-tensor
           #:complex-tensor
           #:tensor-p
           #:make-tensor))
(setf (documentation (find-package '#:cl-dmrg/tensors) t)
      "Dense tensors whose indices have names, contracted by those names.")

(defpackage #:cl-dmrg/decompositions
  (:use #:cl #:cl-dmrg/conditions #:cl-dmrg/generic-interface #:cl-dmrg/tensors)
  (:import-from #:cl-dmrg/conditions
                #:argument-fail
                #:range-fail)
  (:import-from #:cl-dmrg/arithmetic
                #:parts
                #:make-parts
                #:+unit+
                #:floored
                #:modulus
                #:column-product
                #:squared-norm
                #:subtract-complex-multiple
                #:rotate
                #:turn-phase
                #:swap-columns
                #:divide-column
                #:largest-exponent
                #:gathered
                #:rescale
                #:scaled-back)
  (:import-from #:cl-dmrg/tensors
                #:tensor-parts
                #:dense-tensor-from
                #:check-tensor
                #:find-index
                #:names
                #:dimensions
                #:check-names
                #:check-new-names)
  (:export #:decomposition
           #:orthogonal-triangular
           #:triangular-orthogonal
           #:singular-value-decomposition
           #:svd-sweeps
           #:svd-split-tie-p))
(setf (documentation (find-package '#:cl-dmrg/decompositions) t)
      "QR, LQ and truncated singular value decompositions of tensors.")

(defpackage #:cl-dmrg
  (:use #:cl #:cl-dmrg/conditions #:cl-dmrg/generic-interface #:cl-dmrg/tensors #:cl-dmrg/decompositions))
(setf (documentation (find-package '#:cl-dmrg) t)
      "Matrix product states and operators in floating point with controlled
truncation.  Exports every symbol of the public layers.")
