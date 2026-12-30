;;;; cl-dmrg.asd

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(asdf:defsystem "cl-dmrg"
  :description "Matrix product states and operators for quantum many-body problems, in floating point with controlled truncation. So far: labelled dense tensors and their decompositions, and matrix product states."
  :version (:read-file-form "VERSION")
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :homepage "https://thephoeron.github.io/cl-dmrg/"
  :source-control (:git "https://github.com/thephoeron/cl-dmrg.git")
  :bug-tracker "https://github.com/thephoeron/cl-dmrg/issues"
  :depends-on ((:version "cl-isaac" "2.0.0"))
  :pathname "src/"
  :serial t
  :components ((:file "package")
               (:file "conditions")
               (:file "generic-interface")
               (:file "arithmetic")
               (:file "tensors")
               (:file "orthogonal")
               (:file "singular-values")
               (:file "random")
               (:file "states")
               (:file "measurements")
               (:file "sampling")
               (:file "cl-dmrg"))
  :in-order-to ((asdf:test-op (asdf:test-op "cl-dmrg/tests"))))

;;; cl-falsify is in the Quicklisp dist of 2026-12-26 and later.
(asdf:defsystem "cl-dmrg/tests"
  :description "The cl-falsify test suite for cl-dmrg."
  :version (:read-file-form "VERSION")
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :depends-on ("cl-dmrg" "cl-falsify")
  :pathname "tests/"
  :serial t
  :components ((:file "package")
               (:file "reference")
               (:file "suite")
               (:file "conditions")
               (:file "tensors")
               (:file "orthogonal")
               (:file "singular-values")
               (:file "chains")
               (:file "random")
               (:file "states")
               (:file "measurements")
               (:file "sampling")
               (:file "packages"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-DMRG/TESTS:ALL")))
