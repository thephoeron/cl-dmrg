;;;; cl-dmrg.asd

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(asdf:defsystem "cl-dmrg"
  :description "Matrix product states and operators for quantum many-body problems, in floating point with controlled truncation. So far: labelled dense tensors, and their QR, LQ and truncated singular value decompositions."
  :version (:read-file-form "VERSION")
  :author "Claude (Anthropic)"
  :maintainer "\"the Phoeron\" Colin J.E. Lupton <thephoeron@protonmail.com>"
  :license "MIT"
  :homepage "https://thephoeron.github.io/cl-dmrg/"
  :source-control (:git "https://github.com/thephoeron/cl-dmrg.git")
  :bug-tracker "https://github.com/thephoeron/cl-dmrg/issues"
  :depends-on ()
  :pathname "src/"
  :serial t
  :components ((:file "package")
               (:file "conditions")
               (:file "generic-interface")
               (:file "arithmetic")
               (:file "tensors")
               (:file "orthogonal")
               (:file "singular-values")
               (:file "cl-dmrg"))
  :in-order-to ((asdf:test-op (asdf:test-op "cl-dmrg/tests"))))

;;; cl-falsify is not in Quicklisp: clone https://github.com/thephoeron/cl-falsify
;;; into ~/quicklisp/local-projects/, or anywhere ASDF looks.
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
               (:file "packages"))
  :perform (asdf:test-op (op c)
             (uiop:symbol-call '#:cl-falsify '#:test-system "CL-DMRG/TESTS:ALL")))
