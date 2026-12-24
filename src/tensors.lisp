;;;; src/tensors.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Dense tensors with named indices.
;;;;
;;;; A tensor holds a list of indices, each a name and a dimension, and its
;;;; entries, the last index varying fastest.  Names are compared with EQUAL and
;;;; are distinct within a tensor.  Two tensors are contracted over the names
;;;; they share, so an index is kept out of a contraction by renaming it.
;;;;
;;;; The entries are double-floats, or for a complex tensor two vectors of them,
;;;; the real parts and the imaginary parts.  Each is zero or a normalised
;;;; number: no tensor holds a NaN or an infinity.  Every operation makes new
;;;; vectors, so a change to one tensor never shows in another.

(in-package #:cl-dmrg/tensors)

;;; ------------------------------------------------------------------
;;; Indices

(defclass index ()
  ((name :initarg :name :reader index-name
         :documentation "What the index is called: any object, compared with EQUAL.")
   (dimension :initarg :dimension :reader index-dimension
              :documentation "How many values the index takes, a positive integer."))
  (:documentation "An index of a tensor: a name and a dimension.  MAKE-INDEX makes one."))

(defmethod print-object ((index index) stream)
  "Print INDEX with its name and dimension."
  (print-unreadable-object (index stream :type t)
    (format stream "~S ~D" (index-name index) (index-dimension index))))

(defun make-index (name dimension)
  "The index called NAME, any object, with DIMENSION, a positive integer."
  (unless (typep dimension '(integer 1))
    (argument-fail 'make-index 'dimension dimension "a positive integer"))
  (make-instance 'index :name name :dimension dimension))

(defun index-p (object)
  "True when OBJECT is an index."
  (typep object 'index))

(defun proper-list-p (object)
  "True when OBJECT is a list that ends in NIL."
  (and (listp object) (ignore-errors (list-length object)) (null (cdr (last object)))))

(defun as-indices (operator name value)
  "The indices that VALUE, the argument NAME of OPERATOR, describes: a list of
indices and of lists (name dimension), with distinct names."
  (flet ((fail () (argument-fail operator name value
                                 "a list of indices and lists (name dimension), with positive dimensions and distinct names")))
    (unless (proper-list-p value) (fail))
    (let ((indices (mapcar (lambda (item)
                             (cond ((index-p item) item)
                                   ((and (proper-list-p item) (= (length item) 2) (typep (second item) '(integer 1)))
                                    (make-instance 'index :name (first item) :dimension (second item)))
                                   (t (fail))))
                           value)))
      (unless (distinct-p (mapcar #'index-name indices)) (fail))
      indices)))

(defun distinct-p (names)
  "True when no two of NAMES are EQUAL."
  (loop for (name . rest) on names never (member name rest :test #'equal)))

;;; ------------------------------------------------------------------
;;; Tensors

(defclass tensor ()
  ((indices :initarg :indices :documentation "The indices, a list whose names are distinct."))
  (:documentation "An array whose indices have names.  An abstract class."))

(defclass dense-tensor (tensor)
  ()
  (:documentation "A tensor that stores every entry, the last index varying fastest.  An
abstract class: MAKE-TENSOR makes tensors of its two subclasses."))

(defclass real-tensor (dense-tensor)
  ((entries :initarg :entries :documentation "The entries, a vector of double-floats."))
  (:documentation "A dense tensor of double-floats."))

(defclass complex-tensor (dense-tensor)
  ((real-parts :initarg :real-parts :documentation "The real parts, a vector of double-floats.")
   (imaginary-parts :initarg :imaginary-parts
                    :documentation "The imaginary parts, a vector of double-floats."))
  (:documentation "A dense tensor of complex double-floats."))

(defun tensor-p (object)
  "True when OBJECT is a tensor."
  (typep object 'tensor))

(defmethod print-object ((tensor tensor) stream)
  "Print TENSOR with the names and dimensions of its indices, not its entries."
  (print-unreadable-object (tensor stream :type t)
    (format stream "~{(~{~S ~D~})~^ ~}"
            (mapcar (lambda (index) (list (index-name index) (index-dimension index))) (indices tensor)))))

(defgeneric tensor-parts (tensor)
  (:documentation "The vectors that hold the entries of a dense tensor: the real parts, and the
imaginary parts or NIL."))

(defmethod tensor-parts ((tensor real-tensor))
  "The entries, and NIL."
  (values (slot-value tensor 'entries) nil))

(defmethod tensor-parts ((tensor complex-tensor))
  "The real parts and the imaginary parts."
  (values (slot-value tensor 'real-parts) (slot-value tensor 'imaginary-parts)))

(defun dense-tensor-from (indices re im)
  "The dense tensor with INDICES and the parts RE and IM, real when IM is NIL.  The
tensor takes the vectors as its own."
  (if im
      (make-instance 'complex-tensor :indices indices :real-parts re :imaginary-parts im)
      (make-instance 'real-tensor :indices indices :entries re)))

(defun names (indices)
  "The names of INDICES."
  (mapcar #'index-name indices))

(defun dimensions (indices)
  "The dimensions of INDICES."
  (mapcar #'index-dimension indices))

(defun count-entries (operator indices)
  "The product of the dimensions of INDICES.  Signals ARGUMENT-ERROR from OPERATOR
when no array could be that large."
  (let ((size (reduce #'* (dimensions indices))))
    (unless (< size (min array-dimension-limit array-total-size-limit))
      (argument-fail operator 'indices (dimensions indices) "dimensions whose product an array can have"))
    size))

(defmethod indices ((tensor tensor))
  "The indices of TENSOR."
  (copy-list (slot-value tensor 'indices)))

(defmethod rank ((tensor tensor))
  "The number of indices of TENSOR."
  (length (slot-value tensor 'indices)))

(defmethod size ((tensor tensor))
  "The product of the dimensions of TENSOR."
  (reduce #'* (dimensions (slot-value tensor 'indices))))

;;; ------------------------------------------------------------------
;;; Entries

(defun number-parts (operator value)
  "The real part of the number VALUE, and its imaginary part or NIL, as finite
double-floats."
  (unless (numberp value) (argument-fail operator 'value value "a number"))
  (flet ((part (x) (or (finite-double x) (range-fail operator value))))
    (if (complexp value)
        (values (part (realpart value)) (part (imagpart value)))
        (values (part value) nil))))

(defun contents-list (contents dimensions)
  "The entries of CONTENTS, nested sequences or an array with DIMENSIONS, in
order.  Signals ARGUMENT-ERROR when they have other dimensions."
  (let ((entries '()))
    (labels ((fail () (argument-fail 'make-tensor 'initial-contents contents
                                     (format nil "an array or nested sequences with the dimensions ~S" dimensions)))
             (walk (contents dimensions)
               (cond ((null dimensions) (push contents entries))
                     ((or (vectorp contents) (proper-list-p contents))
                      (unless (= (length contents) (first dimensions)) (fail))
                      (map nil (lambda (part) (walk part (rest dimensions))) contents))
                     (t (fail)))))
      (if (and (arrayp contents) (/= (array-rank contents) 1))
          (if (equal (array-dimensions contents) dimensions)
              (dotimes (i (array-total-size contents)) (push (row-major-aref contents i) entries))
              (fail))
          (walk contents dimensions)))
    (nreverse entries)))

(defun make-tensor (indices &key (initial-element 0) (initial-contents nil contents-p) element-type)
  "A dense tensor with INDICES, a list of indices and of lists (name dimension).

Its entries are INITIAL-CONTENTS, nested sequences or an array of numbers with
the same dimensions, or a number for a tensor with no indices.  Without them,
every entry is the number INITIAL-ELEMENT.  ELEMENT-TYPE is DOUBLE-FLOAT or
(COMPLEX DOUBLE-FLOAT); by default the tensor is complex when a number given is.
Each number becomes a double-float or two, and signals OUT-OF-RANGE when it is
NaN, infinite or too large for one."
  (let* ((indices (as-indices 'make-tensor 'indices indices))
         (size (count-entries 'make-tensor indices))
         (entries (if contents-p (contents-list initial-contents (dimensions indices)) (list initial-element)))
         (complex (cond ((null element-type) (some #'complexp entries))
                        ((equal element-type 'double-float) nil)
                        ((equal element-type '(complex double-float)) t)
                        (t (argument-fail 'make-tensor 'element-type element-type
                                          "DOUBLE-FLOAT or (COMPLEX DOUBLE-FLOAT)"))))
         (re (make-parts size)) (im (when complex (make-parts size))))
    (flet ((put (i value)
             (multiple-value-bind (a b) (number-parts 'make-tensor value)
               (setf (aref re i) a)
               (cond (im (setf (aref im i) (or b 0d0)))
                     (b (argument-fail 'make-tensor 'element-type element-type
                                       "(COMPLEX DOUBLE-FLOAT), for a complex number"))))))
      (if contents-p
          (loop for value in entries for i from 0 do (put i value))
          (dotimes (i size) (put i initial-element))))
    (dense-tensor-from indices re im)))

(defun place (operator tensor subscripts)
  "Where the entry of TENSOR at SUBSCRIPTS is in its vectors."
  (let ((dimensions (dimensions (slot-value tensor 'indices))))
    (unless (and (= (length subscripts) (length dimensions))
                 (every (lambda (i dimension) (and (integerp i) (< -1 i dimension))) subscripts dimensions))
      (argument-fail operator 'subscripts subscripts
                     (format nil "one integer from 0 for each of the dimensions ~S" dimensions)))
    (loop with place = 0
          for i in subscripts for dimension in dimensions
          do (setf place (+ i (* place dimension)))
          finally (return place))))

(defmethod element ((tensor real-tensor) &rest subscripts)
  "A double-float."
  (aref (tensor-parts tensor) (place 'element tensor subscripts)))

(defmethod element ((tensor complex-tensor) &rest subscripts)
  "A complex double-float."
  (let ((i (place 'element tensor subscripts)))
    (multiple-value-bind (re im) (tensor-parts tensor) (complex (aref re i) (aref im i)))))

(defmethod (setf element) (value (tensor real-tensor) &rest subscripts)
  "Store a real number; a complex one signals ARGUMENT-ERROR."
  (let ((i (place 'element tensor subscripts)))
    (multiple-value-bind (a b) (number-parts 'element value)
      (when b (argument-fail 'element 'value value "a real number, for a real tensor"))
      (setf (aref (tensor-parts tensor) i) a))))

(defmethod (setf element) (value (tensor complex-tensor) &rest subscripts)
  "Store a number."
  (let ((i (place 'element tensor subscripts)))
    (multiple-value-bind (a b) (number-parts 'element value)
      (multiple-value-bind (re im) (tensor-parts tensor)
        (complex (setf (aref re i) a) (setf (aref im i) (or b 0d0)))))))

;;; ------------------------------------------------------------------
;;; Checking arguments

(defun check-tensor (operator name value)
  "Signal ARGUMENT-ERROR from OPERATOR unless VALUE is a dense tensor."
  (unless (typep value 'dense-tensor) (argument-fail operator name value "a dense tensor")))

(defun check-names (operator name value indices)
  "Signal ARGUMENT-ERROR from OPERATOR unless VALUE, its argument NAME, is a list of
distinct names of INDICES."
  (unless (and (proper-list-p value) (distinct-p value)
               (subsetp value (names indices) :test #'equal))
    (argument-fail operator name value (format nil "a list of distinct names from ~S" (names indices)))))

(defun check-new-names (operator name value indices)
  "Signal ARGUMENT-ERROR from OPERATOR, about VALUE, its argument NAME, unless INDICES
have distinct names."
  (unless (distinct-p (names indices))
    (argument-fail operator name value (format nil "such that the names of the result are distinct, not ~S" (names indices)))))

(defun find-index (name indices)
  "The one of INDICES called NAME, or NIL."
  (find name indices :key #'index-name :test #'equal))

(defun positions (names indices)
  "The positions of NAMES in INDICES."
  (mapcar (lambda (name) (position name indices :key #'index-name :test #'equal)) names))

(defun others (names indices)
  "Those of INDICES whose names are not in NAMES."
  (remove-if (lambda (index) (member (index-name index) names :test #'equal)) indices))

;;; ------------------------------------------------------------------
;;; Rearranging the indices

(defun rearranged (tensor names indices exponent)
  "The parts of TENSOR with its indices in the order of NAMES, multiplied by
2^-EXPONENT as GATHERED does; INDICES are those of TENSOR."
  (multiple-value-bind (re im) (tensor-parts tensor)
    (let ((dimensions (dimensions indices)) (order (positions names indices)))
      (values (gathered re dimensions order exponent) (gathered im dimensions order exponent)))))

(defmethod permute-indices ((tensor dense-tensor) names)
  "A tensor with the same entries at the same named places."
  (let ((indices (indices tensor)))
    (check-names 'permute-indices 'names names indices)
    (unless (= (length names) (length indices))
      (argument-fail 'permute-indices 'names names (format nil "all of the names ~S" (names indices))))
    (multiple-value-bind (re im) (rearranged tensor names indices nil)
      (dense-tensor-from (mapcar (lambda (name) (find-index name indices)) names) re im))))

(defun with-indices (tensor indices)
  "A copy of TENSOR's entries, in the same order, with INDICES."
  (multiple-value-bind (re im) (tensor-parts tensor)
    (dense-tensor-from indices (copy-seq re) (when im (copy-seq im)))))

(defmethod rename-indices ((tensor dense-tensor) &rest names)
  "A tensor with the same entries."
  (unless (evenp (length names))
    (argument-fail 'rename-indices 'names names "old names and new names in turn"))
  (let* ((indices (indices tensor))
         (old (loop for name in names by #'cddr collect name)) (new (loop for name in (rest names) by #'cddr collect name))
         (renamed (mapcar (lambda (index)
                            (let ((at (position (index-name index) old :test #'equal)))
                              (if at (make-index (nth at new) (index-dimension index)) index)))
                          indices)))
    (check-names 'rename-indices 'names old indices)
    (check-new-names 'rename-indices 'names names renamed)
    (with-indices tensor renamed)))

(defmethod merge-indices ((tensor dense-tensor) names new-name)
  "A tensor of the same size and lower rank."
  (let ((indices (indices tensor)))
    (check-names 'merge-indices 'names names indices)
    (when (null names) (argument-fail 'merge-indices 'names names "a list of at least one name"))
    (let* ((merged (make-index new-name (reduce #'* (mapcar (lambda (name) (index-dimension (find-index name indices))) names))))
           (at (position (first names) indices :key #'index-name :test #'equal))
           (before (others names (subseq indices 0 at))) (after (others names (nthcdr at indices)))
           (result (append before (list merged) after)))
      (check-new-names 'merge-indices 'new-name new-name result)
      (multiple-value-bind (re im) (rearranged tensor (append (names before) names (names after)) indices nil)
        (dense-tensor-from result re im)))))

(defmethod split-index ((tensor dense-tensor) name new-indices)
  "A tensor of the same size and higher rank.  Signals INDEX-MISMATCH when the new
dimensions don't multiply to the old one."
  (let ((indices (indices tensor)) (parts (as-indices 'split-index 'new-indices new-indices)))
    (check-names 'split-index 'name (list name) indices)
    (let ((dimension (index-dimension (find-index name indices))) (product (reduce #'* (dimensions parts))))
      (unless (= dimension product)
        (error 'index-mismatch :operator 'split-index :index name :expected product :actual dimension)))
    (let ((result (mapcan (lambda (index) (if (equal (index-name index) name) (copy-list parts) (list index))) indices)))
      (check-new-names 'split-index 'new-indices new-indices result)
      (with-indices tensor result))))

;;; ------------------------------------------------------------------
;;; Vector-space operations

(defun check-same-indices (operator a b)
  "Signal ARGUMENT-ERROR unless the indices A and B have the same names, and
INDEX-MISMATCH unless they have the same dimensions."
  (when (set-exclusive-or (names a) (names b) :test #'equal)
    (argument-fail operator 'a-and-b (list (names a) (names b)) "two tensors with the same index names"))
  (check-same-dimensions operator (names a) a b))

(defun check-same-dimensions (operator names a b)
  "Signal INDEX-MISMATCH unless each of NAMES has one dimension in the indices A and B."
  (dolist (name names)
    (let ((expected (index-dimension (find-index name a))) (actual (index-dimension (find-index name b))))
      (unless (= expected actual)
        (error 'index-mismatch :operator operator :index name :expected expected :actual actual)))))

(defun exponent-of (tensor &optional other)
  "The exponent of the largest part of TENSOR, and of OTHER when it is given, or 0
when all are zero."
  (flet ((exponent (tensor) (multiple-value-call #'largest-exponent (tensor-parts tensor))))
    (let ((exponents (remove nil (list (exponent tensor) (when other (exponent other))))))
      (if exponents (reduce #'max exponents) 0))))

(defun result-tensor (operator indices re im exponent)
  "The tensor with INDICES and the parts RE and IM times 2^EXPONENT, or
OUT-OF-RANGE from OPERATOR."
  (unless (rescale re im exponent) (range-fail operator))
  (dense-tensor-from indices re im))

(defmethod norm ((tensor dense-tensor))
  "Computed on scaled entries, so that no square leaves the range."
  (let ((exponent (exponent-of tensor)) (indices (indices tensor)))
    (multiple-value-bind (re im) (rearranged tensor (names indices) indices exponent)
      (or (scaled-back (sqrt (column-product re im 0 re im 0 (length re))) exponent)
          (range-fail 'norm)))))

(defmethod inner-product ((bra dense-tensor) (ket dense-tensor))
  "Computed on scaled entries, so that no product leaves the range."
  (let ((bra-indices (indices bra)) (ket-indices (indices ket)) (e (exponent-of bra)) (f (exponent-of ket)))
    (check-same-indices 'inner-product bra-indices ket-indices)
    (multiple-value-bind (ar ai) (rearranged bra (names bra-indices) bra-indices e)
      (multiple-value-bind (br bi) (rearranged ket (names bra-indices) ket-indices f)
        (multiple-value-bind (a b) (column-product ar ai 0 br bi 0 (length ar))
          (flet ((part (x) (or (scaled-back x (+ e f)) (range-fail 'inner-product))))
            (if (or ai bi) (complex (part a) (part b)) (part a))))))))

(defmethod scale ((tensor dense-tensor) factor)
  "A complex FACTOR makes a complex tensor."
  ;; A contraction with a tensor of one entry and no indices.
  (multiple-value-bind (a b) (number-parts 'scale factor)
    (flet ((one (x) (when x (fill (make-parts 1) x))))
      (let* ((factor (dense-tensor-from '() (one a) (one b))) (e (exponent-of tensor)) (f (exponent-of factor))
             (indices (indices tensor)))
        (multiple-value-bind (ar ai) (rearranged tensor (names indices) indices e)
          (multiple-value-bind (br bi) (rearranged factor '() '() f)
            (multiple-value-bind (re im) (multiply-matrices br bi ar ai 1 1 (length ar))
              (result-tensor 'scale indices re im (+ e f)))))))))

(defmethod add ((a dense-tensor) (b dense-tensor))
  "Complex when either tensor is."
  (let* ((a-indices (indices a)) (b-indices (indices b)) (e (exponent-of a b)))
    (check-same-indices 'add a-indices b-indices)
    (multiple-value-bind (ar ai) (rearranged a (names a-indices) a-indices e)
      (multiple-value-bind (br bi) (rearranged b (names a-indices) b-indices e)
        (flet ((sum (x y) (if (and x y) (map-into x #'+ x y) (or x y))))
          (result-tensor 'add a-indices (sum ar br) (sum ai bi) e))))))

(defmethod conjugate-entries ((tensor dense-tensor))
  "A real tensor gives a copy."
  (multiple-value-bind (re im) (tensor-parts tensor)
    ;; Subtraction from 0 rather than negation, which would make -0.0 of 0.
    (dense-tensor-from (indices tensor) (copy-seq re) (when im (map-into (make-parts (length im)) (lambda (x) (- 0d0 x)) im)))))

;;; ------------------------------------------------------------------
;;; Contraction

(defmethod contract ((a dense-tensor) (b dense-tensor) &key (over nil over-p))
  "As a product of two matrices: A's other indices by those summed over, times
those by B's others."
  (let* ((a-indices (indices a)) (b-indices (indices b))
         (names (if over-p over (intersection-in-order a-indices b-indices))))
    (check-names 'contract 'over names a-indices)
    (check-names 'contract 'over names b-indices)
    (check-same-dimensions 'contract names a-indices b-indices)
    (let* ((a-others (others names a-indices)) (b-others (others names b-indices))
           (result (append a-others b-others)) (e (exponent-of a)) (f (exponent-of b)))
      (check-new-names 'contract 'over names result)
      (count-entries 'contract result)
      (multiple-value-bind (ar ai) (rearranged a (append (names a-others) names) a-indices e)
        (multiple-value-bind (br bi) (rearranged b (append names (names b-others)) b-indices f)
          (let ((rows (reduce #'* (dimensions a-others))) (columns (reduce #'* (dimensions b-others))))
            (multiple-value-bind (re im) (multiply-matrices ar ai br bi rows (/ (length ar) rows) columns)
              (result-tensor 'contract result re im (+ e f)))))))))

(defun intersection-in-order (a b)
  "The names that the indices A and B share, in A's order."
  (remove-if-not (lambda (name) (find-index name b)) (names a)))
