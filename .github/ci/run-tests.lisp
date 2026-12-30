;;;; .github/ci/run-tests.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Load cl-dmrg and its cl-falsify suite from this checkout through Quicklisp
;;;; and run the suite.  Print CL-DMRG-TESTS-PASSED and exit 0 only when it
;;;; passes; exit 1 on any test failure or error.  The workflow looks for the
;;;; line as well as the exit code, because on ECL an internal error can end the
;;;; run with exit code 0.
;;;;
;;;; Loading this file runs the tests from any directory:
;;;;
;;;;   sbcl --non-interactive --load .github/ci/run-tests.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))

(format t "~&IMPLEMENTATION: ~A ~A~%" (lisp-implementation-type) (lisp-implementation-version))

(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
      asdf:*central-registry*)

(handler-case
    (progn
      (uiop:symbol-call '#:ql '#:quickload "cl-dmrg/tests")
      (asdf:test-system "cl-dmrg")
      (format t "~&CL-DMRG-TESTS-PASSED~%")
      (finish-output)
      (uiop:quit 0))
  (serious-condition (condition)
    (format *error-output* "~&Test run failed: ~S: ~A~%" (type-of condition) condition)
    (finish-output *error-output*)
    (uiop:quit 1)))
