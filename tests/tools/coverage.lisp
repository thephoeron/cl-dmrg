;;;; tests/tools/coverage.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Branch coverage of cl-dmrg under its cl-falsify suite, on SBCL with
;;;; sb-cover.  Writes an HTML report to coverage/ in the repository, and exits 1
;;;; if the suite fails.  Run it from any directory:
;;;;
;;;;   sbcl --non-interactive --load tests/tools/coverage.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(require :sb-cover)

(defparameter *root*
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
  "The repository.")

(push *root* asdf:*central-registry*)
;; Compiled files with counters in them are no use to anything else.
(asdf:initialize-output-translations
 (list :output-translations (list *root* (merge-pathnames "coverage/compiled/" *root*)) :inherit-configuration))
(uiop:symbol-call '#:ql '#:quickload "cl-falsify" :silent t)
(declaim (optimize sb-cover:store-coverage-data))
(asdf:load-system "cl-dmrg" :force t)
(declaim (optimize (sb-cover:store-coverage-data 0)))
(asdf:load-system "cl-dmrg/tests")
(let ((report (uiop:symbol-call '#:cl-falsify '#:run (uiop:find-symbol* '#:all '#:cl-dmrg/tests))))
  (sb-cover:report (merge-pathnames "coverage/" *root*))
  (uiop:quit (if (uiop:symbol-call '#:cl-falsify '#:report-passed-p report) 0 1)))
