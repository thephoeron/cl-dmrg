;;;; tests/package.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-user)

(defpackage #:cl-dmrg/tests
  (:use #:cl #:cl-dmrg #:cl-falsify)
  (:documentation "The cl-falsify test suite for cl-dmrg.")
  (:export #:all))
