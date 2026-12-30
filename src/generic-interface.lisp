;;;; src/generic-interface.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; The generic functions.  Tensors, decompositions and matrix product states
;;;; define methods on them; matrix product operators will add theirs.  Each
;;;; function has a method for any object, which signals ARGUMENT-ERROR.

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
double-float.  The entries of a matrix product state are its amplitudes."))

(defgeneric inner-product (bra ket)
  (:documentation "The sum over all entries of the conjugate of BRA's times KET's, matched by
the names of their indices, or for two matrix product states by their sites.  A
double-float when both are real, and otherwise a complex double-float.  It is 0
when it is too small for a normalised double-float, as the overlap of two states
of a long chain can be."))

(defgeneric scale (object factor)
  (:documentation "OBJECT, a tensor or a matrix product state, with each entry multiplied by
the number FACTOR."))

(defgeneric add (a b)
  (:documentation "The sum of A and B, matched by the names of their indices, in A's order."))

(defgeneric conjugate-entries (object)
  (:documentation "OBJECT, a tensor or a matrix product state, with each entry conjugated.  Its
indices don't change."))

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
;;; Matrix product states
;;;
;;; The sites of a chain of N are numbered from 0 to N - 1.  Cut K, from 1 to
;;; N - 1, has K sites to its left.

(defgeneric site-count (state)
  (:documentation "The number of sites of STATE."))

(defgeneric site-dimensions (state)
  (:documentation "The dimensions of the sites of STATE, as a fresh list."))

(defgeneric bond-dimensions (state)
  (:documentation "The dimensions of the bonds of STATE at cuts 1, 2 and so on, as a fresh list.
A chain of one site has none."))

(defgeneric site-tensor (state site)
  (:documentation "A copy of the tensor of STATE at SITE.  Its indices are called (:BOND SITE),
(:SITE SITE) and (:BOND SITE+1), so that the tensors of neighbours share the
bond between them.  The bonds at the two ends of the chain have dimension 1."))

(defgeneric orthogonality-centre (state)
  (:documentation "The site of STATE whose tensor holds the norm.  The tensors to its left, read
with their left bond and site as rows, have orthonormal columns; those to its
right, read with their left bond as rows, have orthonormal rows.  So STATE is
left-canonical when this is the last site, and right-canonical when it is 0."))

(defgeneric move-centre (state site &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  (:documentation "The same vector as STATE, with its orthogonality centre at SITE.  With a limit,
each bond crossed on the way is truncated, as TRUNCATE-DECOMPOSITION says; then
the vector changes too, and NORMALIZE, when true, gives the result the norm 1.

Returns the state; the share of the squared norm that truncation lost, from 0 to
1; and true when it parted two tied Schmidt values."))

(defgeneric truncate-bonds (state &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  (:documentation "STATE with every bond truncated in turn from right to left, as
TRUNCATE-DECOMPOSITION says, and its orthogonality centre at site 0.  The limits
hold at each bond, not for all of them together.  The norm falls with what is
lost, unless NORMALIZE is true, which makes it 1.

Returns what MOVE-CENTRE does.  The share W that was lost is exact, to within
rounding: the squared norm of the difference between STATE and the result, before
it is normalised, is W times the squared norm of STATE."))

(defgeneric normalize (state)
  (:documentation "STATE divided by its norm, which can't be 0."))

(defgeneric amplitude (state outcome)
  (:documentation "The entry of STATE, as a vector, at OUTCOME, a sequence of one integer from 0 for
each site."))

(defgeneric dense-vector (state)
  (:documentation "Every entry of STATE in a fresh vector, the last site varying fastest.  Its
size is the product of the dimensions of the sites, so this is for short chains."))

(defgeneric expectation-value (state operators)
  (:documentation "The mean, in STATE divided by its norm, of a product of operators at different
sites.  OPERATORS is a list of lists (site operator).  An operator is a square
array or nested sequences: its entry in row I and column J takes the basis state
J to I.  An empty list gives 1.  The mean is a double-float when STATE and the
operators are real, and otherwise a complex double-float."))

(defgeneric correlations (state a b &key sites)
  (:documentation "The means of A at one site times B at another, in STATE divided by its norm, as an
array.  The entry in row I and column J has A at the Ith of SITES and B at the
Jth; where these are one site, it is the mean of the operator A B.  SITES is a list
of different sites, by default all of them.  The product of the two means isn't
subtracted.  A and B are operators as in EXPECTATION-VALUE."))

(defgeneric schmidt-values (state cut)
  (:documentation "The Schmidt values of STATE, divided by its norm, at CUT: a fresh vector of
double-floats, largest first, whose squares add up to 1.  There are as many as the
bond there needs, and those that should be zero may be at the level of rounding."))

(defgeneric entanglement-entropy (state cut)
  (:documentation "The von Neumann entropy of either side of STATE at CUT, in nats: minus the sum of
P ln P over the squares P of SCHMIDT-VALUES."))

(defgeneric entanglement-entropies (state)
  (:documentation "The ENTANGLEMENT-ENTROPY of STATE at cuts 1, 2 and so on, as a fresh list."))

(defgeneric draw-outcomes (state count source)
  (:documentation "A list of COUNT outcomes of measuring every site of STATE in its basis, each drawn
with its own probability.  An outcome is a fresh vector of one integer from 0 for
each site.  SOURCE gives the random numbers, one for each site of each outcome: it
is what MAKE-RANDOM-SOURCE returns, or any function of no arguments whose values
are double-floats from 0 up to but not 1."))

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
  (argument-fail 'norm 'object object "a tensor or a matrix product state"))

(defmethod inner-product (bra ket)
  "Signal ARGUMENT-ERROR: BRA and KET have no inner product."
  (argument-fail 'inner-product 'bra-and-ket (list bra ket) "two tensors or two matrix product states"))

(defmethod scale (object factor)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (declare (ignore factor))
  (argument-fail 'scale 'object object "a tensor or a matrix product state"))

(defmethod add (a b)
  "Signal ARGUMENT-ERROR: A and B have no sum."
  (argument-fail 'add 'a-and-b (list a b) "two tensors"))

(defmethod conjugate-entries (object)
  "Signal ARGUMENT-ERROR: OBJECT has no entries."
  (argument-fail 'conjugate-entries 'object object "a tensor or a matrix product state"))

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

(defmethod site-count (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'site-count 'state state "a matrix product state"))

(defmethod site-dimensions (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'site-dimensions 'state state "a matrix product state"))

(defmethod bond-dimensions (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'bond-dimensions 'state state "a matrix product state"))

(defmethod site-tensor (state site)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore site))
  (argument-fail 'site-tensor 'state state "a matrix product state"))

(defmethod orthogonality-centre (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'orthogonality-centre 'state state "a matrix product state"))

(defmethod move-centre (state site &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore site maximum-bond maximum-discarded-weight tie-tolerance normalize))
  (argument-fail 'move-centre 'state state "a matrix product state"))

(defmethod truncate-bonds (state &key maximum-bond maximum-discarded-weight tie-tolerance normalize)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore maximum-bond maximum-discarded-weight tie-tolerance normalize))
  (argument-fail 'truncate-bonds 'state state "a matrix product state"))

(defmethod normalize (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'normalize 'state state "a matrix product state"))

(defmethod amplitude (state outcome)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore outcome))
  (argument-fail 'amplitude 'state state "a matrix product state"))

(defmethod dense-vector (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'dense-vector 'state state "a matrix product state"))

(defmethod expectation-value (state operators)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore operators))
  (argument-fail 'expectation-value 'state state "a matrix product state"))

(defmethod correlations (state a b &key sites)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore a b sites))
  (argument-fail 'correlations 'state state "a matrix product state"))

(defmethod schmidt-values (state cut)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore cut))
  (argument-fail 'schmidt-values 'state state "a matrix product state"))

(defmethod entanglement-entropy (state cut)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore cut))
  (argument-fail 'entanglement-entropy 'state state "a matrix product state"))

(defmethod entanglement-entropies (state)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (argument-fail 'entanglement-entropies 'state state "a matrix product state"))

(defmethod draw-outcomes (state count source)
  "Signal ARGUMENT-ERROR: STATE isn't a matrix product state."
  (declare (ignore count source))
  (argument-fail 'draw-outcomes 'state state "a matrix product state"))
