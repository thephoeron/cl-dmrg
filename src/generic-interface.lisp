;;;; src/generic-interface.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The generic functions.  Tensors and decompositions define methods on them
;;;; now; matrix product states and operators will add theirs.  Each function
;;;; has a method for any object, which signals ARGUMENT-ERROR.

(in-package #:cl-dmrg/generic-interface)

;;; ------------------------------------------------------------------
;;; What an object is made of

(defgeneric indices (object)
  (:documentation "The indices of OBJECT, in order, as a fresh list of INDEX objects."))

(defgeneric rank (object)
  (:documentation "The number of indices of OBJECT."))

(defgeneric size (object)
  (:documentation "The number of entries of OBJECT: the product of its dimensions, and 1 for a
tensor with no indices."))

(defgeneric element (object &rest subscripts)
  (:documentation "The entry of OBJECT at SUBSCRIPTS, one integer from 0 for each index, in the
order of INDICES.  SETF of it changes the entry."))

(defgeneric (setf element) (value object &rest subscripts)
  (:documentation "Make VALUE the entry of OBJECT at SUBSCRIPTS, and return the number stored."))

;;; ------------------------------------------------------------------
;;; Vector-space operations

(defgeneric norm (object)
  (:documentation "The square root of the sum of the squared moduli of OBJECT's entries, as a
double-float."))

(defgeneric inner-product (bra ket)
  (:documentation "The sum over all entries of the conjugate of BRA's times KET's, matched by
the names of their indices.  A double-float when both are real, and otherwise
a complex double-float."))

(defgeneric scale (object factor)
  (:documentation "OBJECT with each entry multiplied by the number FACTOR."))

(defgeneric add (a b)
  (:documentation "The sum of A and B, matched by the names of their indices, in A's order."))

(defgeneric conjugate-entries (object)
  (:documentation "OBJECT with each entry conjugated.  Its indices don't change."))

;;; ------------------------------------------------------------------
;;; Indices

(defgeneric contract (a b &key over)
  (:documentation "The contraction of A and B: the sum, over the indices named in OVER, of the
products of their entries.  OVER is a list of names, by default every name the
two share; an empty one gives the outer product.  The result has A's other
indices, then B's."))

(defgeneric permute-indices (object names)
  (:documentation "OBJECT with its indices in the order of NAMES, a list of all their names."))

(defgeneric rename-indices (object &rest names)
  (:documentation "OBJECT with some indices renamed.  NAMES alternates old names and new ones,
all replaced at once, so two names can be exchanged."))

(defgeneric merge-indices (object names new-name)
  (:documentation "OBJECT with the indices NAMES made into one, called NEW-NAME, in the place of
the first of them.  The last of NAMES varies fastest along it."))

(defgeneric split-index (object name new-indices)
  (:documentation "OBJECT with the index NAME made into NEW-INDICES, a list of indices or of
lists (name dimension), the last varying fastest.  It undoes MERGE-INDICES when
the merged indices were next to one another, in the order given."))

;;; ------------------------------------------------------------------
;;; Decompositions

(defgeneric qr (object left &key bond)
  (:documentation "The QR decomposition of OBJECT as a matrix, whose rows are the indices named
in the list LEFT and whose columns are the others.  Its left factor Q has the
indices LEFT and BOND, and orthonormal columns; its right factor R has BOND and
the rest.  R is upper triangular, with no negative or complex number on its
diagonal.  The dimension of BOND, a name that is :BOND by default, is the smaller
of the numbers of rows and columns.  Nothing is truncated."))

(defgeneric lq (object left &key bond)
  (:documentation "The LQ decomposition of OBJECT, read as a matrix as QR reads it.  Its left
factor L, lower triangular with no negative or complex number on its diagonal,
has the indices LEFT and BOND; its right factor Q has BOND and the rest, and
orthonormal rows."))

(defgeneric svd (object left &key bond maximum-bond maximum-discarded-weight tie-tolerance maximum-sweeps)
  (:documentation "The singular value decomposition of OBJECT, read as a matrix as QR reads it.
Its left factor has the indices LEFT and BOND, and orthonormal columns; its
right factor has BOND and the rest, and orthonormal rows.  The singular values
come largest first.  MAXIMUM-BOND, MAXIMUM-DISCARDED-WEIGHT and TIE-TOLERANCE
truncate it, as TRUNCATE-DECOMPOSITION says.  Signals NO-CONVERGENCE after
MAXIMUM-SWEEPS sweeps, 30 by default."))

(defgeneric truncate-decomposition (decomposition &key maximum-bond maximum-discarded-weight tie-tolerance)
  (:documentation "DECOMPOSITION with its smallest singular values dropped, and what goes with
them in the factors.  Without a limit nothing is dropped.

MAXIMUM-DISCARDED-WEIGHT, from 0 up to but not 1, drops as many values as it
can while DISCARDED-WEIGHT stays at most this, to within rounding.
MAXIMUM-BOND, a positive integer, keeps at most that many, whatever the weight.
TIE-TOLERANCE, a real that isn't negative, then drops more, so as not to part two
values that differ by at most this fraction, unless that would drop them all.
One value is always kept.  Those kept are not rescaled."))

(defgeneric recompose (decomposition)
  (:documentation "The product of the factors of DECOMPOSITION, as a tensor: what was decomposed,
less what was truncated.  Its indices are those of the left factor and then
those of the right one, without the bond."))

(defgeneric left-factor (decomposition)
  (:documentation "The left factor of DECOMPOSITION, a tensor whose last index is the bond."))

(defgeneric right-factor (decomposition)
  (:documentation "The right factor of DECOMPOSITION, a tensor whose first index is the bond."))

(defgeneric singular-values (decomposition)
  (:documentation "The singular values kept in DECOMPOSITION, largest first, as a fresh vector of
double-floats."))

(defgeneric discarded-weight (decomposition)
  (:documentation "The share of the whole that truncation dropped: the sum of the squares of the
singular values dropped over the sum of the squares of all of them.  A
double-float from 0 to 1, and 0 for a tensor of zeros."))

(defgeneric discarded-norm (decomposition)
  (:documentation "The square root of the sum of the squares of the singular values dropped: the
norm of the difference between what was decomposed and RECOMPOSE's result."))

;;; ------------------------------------------------------------------
;;; Any other object

(defmethod indices (object)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (argument-fail 'indices 'object object "a tensor"))

(defmethod rank (object)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (argument-fail 'rank 'object object "a tensor"))

(defmethod size (object)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (argument-fail 'size 'object object "a tensor"))

(defmethod element (object &rest subscripts)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (declare (ignore subscripts))
  (argument-fail 'element 'object object "a tensor"))

(defmethod (setf element) (value object &rest subscripts)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (declare (ignore value subscripts))
  (argument-fail 'element 'object object "a tensor"))

(defmethod norm (object)
  "Signal ARGUMENT-ERROR: OBJECT has no norm."
  (argument-fail 'norm 'object object "a tensor"))

(defmethod inner-product (bra ket)
  "Signal ARGUMENT-ERROR: BRA and KET have no inner product."
  (argument-fail 'inner-product 'bra-and-ket (list bra ket) "two tensors"))

(defmethod scale (object factor)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (declare (ignore factor))
  (argument-fail 'scale 'object object "a tensor"))

(defmethod add (a b)
  "Signal ARGUMENT-ERROR: A and B have no sum."
  (argument-fail 'add 'a-and-b (list a b) "two tensors"))

(defmethod conjugate-entries (object)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (argument-fail 'conjugate-entries 'object object "a tensor"))

(defmethod contract (a b &key over)
  "Signal ARGUMENT-ERROR: A and B can't be contracted."
  (declare (ignore over))
  (argument-fail 'contract 'a-and-b (list a b) "two tensors"))

(defmethod permute-indices (object names)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (declare (ignore names))
  (argument-fail 'permute-indices 'object object "a tensor"))

(defmethod rename-indices (object &rest names)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (declare (ignore names))
  (argument-fail 'rename-indices 'object object "a tensor"))

(defmethod merge-indices (object names new-name)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (declare (ignore names new-name))
  (argument-fail 'merge-indices 'object object "a tensor"))

(defmethod split-index (object name new-indices)
  "Signal ARGUMENT-ERROR: OBJECT has no indices."
  (declare (ignore name new-indices))
  (argument-fail 'split-index 'object object "a tensor"))

(defmethod qr (object left &key bond)
  "Signal ARGUMENT-ERROR: OBJECT can't be read as a matrix."
  (declare (ignore left bond))
  (argument-fail 'qr 'object object "a tensor"))

(defmethod lq (object left &key bond)
  "Signal ARGUMENT-ERROR: OBJECT can't be read as a matrix."
  (declare (ignore left bond))
  (argument-fail 'lq 'object object "a tensor"))

(defmethod svd (object left &key bond maximum-bond maximum-discarded-weight tie-tolerance maximum-sweeps)
  "Signal ARGUMENT-ERROR: OBJECT can't be read as a matrix."
  (declare (ignore left bond maximum-bond maximum-discarded-weight tie-tolerance maximum-sweeps))
  (argument-fail 'svd 'object object "a tensor"))

(defmethod truncate-decomposition (decomposition &key maximum-bond maximum-discarded-weight tie-tolerance)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no singular values."
  (declare (ignore maximum-bond maximum-discarded-weight tie-tolerance))
  (argument-fail 'truncate-decomposition 'decomposition decomposition "a singular value decomposition"))

(defmethod recompose (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no factors."
  (argument-fail 'recompose 'decomposition decomposition "a decomposition"))

(defmethod left-factor (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no factors."
  (argument-fail 'left-factor 'decomposition decomposition "a decomposition"))

(defmethod right-factor (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no factors."
  (argument-fail 'right-factor 'decomposition decomposition "a decomposition"))

(defmethod singular-values (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no singular values."
  (argument-fail 'singular-values 'decomposition decomposition "a singular value decomposition"))

(defmethod discarded-weight (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no singular values."
  (argument-fail 'discarded-weight 'decomposition decomposition "a singular value decomposition"))

(defmethod discarded-norm (decomposition)
  "Signal ARGUMENT-ERROR: DECOMPOSITION has no singular values."
  (argument-fail 'discarded-norm 'decomposition decomposition "a singular value decomposition"))
