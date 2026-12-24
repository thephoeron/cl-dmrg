;;;; tests/tools/deliberate-breaks.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Shows that the tests can fail.  Each break replaces a piece of a source file
;;;; by something wrong, loads the result, and runs the tests aimed at it, at
;;;; least one of which must fail; then the real source is loaded again.  Prints
;;;; a line for each break, and exits 1 if any goes unnoticed.  Run it from any
;;;; directory:
;;;;
;;;;   sbcl --non-interactive --load tests/tools/deliberate-breaks.lisp

(load (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname)))
(push (uiop:pathname-parent-directory-pathname
       (uiop:pathname-parent-directory-pathname (uiop:pathname-directory-pathname *load-truename*)))
      asdf:*central-registry*)
(uiop:symbol-call '#:ql '#:quickload "cl-dmrg/tests" :silent t)

(in-package #:cl-dmrg/tests)

(defparameter *breaks*
  '(;; Conditions and packages
    ("a condition's reader gives another slot" "conditions"
     ":initarg :expected :reader index-mismatch-expected" ":initarg :actual :reader index-mismatch-expected" slots-and-reports)
    ("a report leaves out a value" "conditions" "but it is ~S.\"" "but it isn't.\"" slots-and-reports)
    ("an error isn't a DMRG-ERROR" "conditions" "(define-condition no-convergence (dmrg-error)" "(define-condition no-convergence (error)"
     hierarchy)
    ("ACCEPT-FACTORS signals when there is no restart" "conditions" "(when restart (invoke-restart restart))" "(invoke-restart restart)"
     accept-factors-without-restart)
    ("a symbol is exported that shouldn't be" "package" "           #:make-tensor))" "           #:make-tensor #:stray))" exports)
    ("a docstring is missing" "tensors" "  \"True when OBJECT is a tensor.\"" "" docstrings)
    ;; Entries
    ("the first index varies fastest" "tensors" "do (setf place (+ i (* place dimension)))"
     "for stride = 1 then (* stride d) for d = dimension do (setf place (+ place (* i stride)))"
     construction-known entries-round-trip)
    ("subscripts aren't checked" "tensors" "(and (integerp i) (< -1 i dimension))" "(and (integerp i) (<= -1 i dimension))" element-errors)
    ("a complex number loses its imaginary part" "tensors" "(cond (im (setf (aref im i) (or b 0d0)))" "(cond (im (setf (aref im i) 0d0))"
     construction-known entries-round-trip)
    ("SETF of ELEMENT changes a copy" "tensors" "(setf (aref (tensor-parts tensor) i) a)" "(setf (aref (copy-seq (tensor-parts tensor)) i) a)"
     entries-round-trip)
    ("equal names pass" "tensors" "never (member name rest :test #'equal)" "never (member name rest)" construction-errors)
    ("NaN and infinity pass" "arithmetic" "(and (<= (- most-positive-double-float) value most-positive-double-float)" "(and t"
     numbers-out-of-range)
    ("a number too large passes" "arithmetic" "((> size (rational most-positive-double-float)) nil)"
     "((> size (rational most-positive-double-float)) most-positive-double-float)" numbers-out-of-range)
    ;; Rearranging and contraction
    ("indices are merged in the reverse order" "tensors" "(append (names before) names (names after)) indices nil)"
     "(append (names before) (reverse names) (names after)) indices nil)" rearranging-known)
    ("indices are permuted by the inverse" "tensors" "(dense-tensor-from (mapcar (lambda (name) (find-index name indices)) names) re im)"
     "(dense-tensor-from (mapcar (lambda (name) (find-index name indices)) (reverse names)) re im)"
     rearranging-keeps-entries)
    ("strides are taken in the wrong order" "arithmetic" "(steps (coerce (mapcar (lambda (i) (nth i strides)) order) 'vector))"
     "(steps (coerce (mapcar (lambda (i) (nth i strides)) (reverse order)) 'vector))" rearranging-keeps-entries contraction-is-exact-sum)
    ("the split of an index isn't checked" "tensors" "(unless (= dimension product)" "(unless t" rearranging-errors)
    ("a product of imaginary parts has the wrong sign" "arithmetic" "(add-row (- b) bi from cr to columns)" "(add-row b bi from cr to columns)"
     contraction-known contraction-is-exact-sum)
    ("the result of a contraction has its indices in the wrong order" "tensors" "(result (append a-others b-others)) (e (exponent-of a))"
     "(result (append b-others a-others)) (e (exponent-of a))" contraction-known contraction-is-exact-sum)
    ("a contraction ignores the names it was given" "tensors" "(names (if over-p over (intersection-in-order a-indices b-indices)))"
     "(names (intersection-in-order a-indices b-indices))" contraction-known contraction-errors)
    ("unequal dimensions aren't noticed" "tensors" "(unless (= expected actual)" "(unless t" contraction-errors vector-space-known)
    ("the last block of a product is left out" "arithmetic" "for high = (min inner (+ low block))"
     "for high = (if (> (+ low block) inner 64) low (min inner (+ low block)))" contraction-large)
    ("a result that overflows passes" "arithmetic" "((> top 1024) nil)
          ((zerop exponent) t)" "((zerop exponent) t)" range-of-products)
    ("an underflow isn't avoided" "arithmetic" "(if (< (abs part) smallest) 0d0 (* (* part first) second))" "(* (* part first) second)"
     range-of-products qr-of-every-kind)
    ;; Vector-space operations
    ("INNER-PRODUCT conjugates its second argument" "tensors" "(complex (part a) (part b))" "(complex (part a) (- (part b)))"
     vector-space-operations vector-space-known)
    ("the norm leaves out the imaginary parts" "tensors" "(sqrt (column-product re im 0 re im 0 (length re)))"
     "(sqrt (column-product re nil 0 re nil 0 (length re)))" vector-space-operations vector-space-known)
    ("ADD matches indices by their places" "tensors" "(rearranged b (names a-indices) b-indices e)" "(rearranged b (names b-indices) b-indices e)"
     vector-space-operations)
    ("CONJUGATE-ENTRIES does nothing" "tensors" "(lambda (x) (- 0d0 x)) im)" "#'identity im)" vector-space-operations)
    ("SCALE ignores the imaginary part of its factor" "tensors" "(one a) (one b))) (e" "(one a) (one (and b 0d0)))) (e" vector-space-known)
    ;; QR and LQ
    ("a reflection has the wrong sign" "orthogonal" "(aref re at) (* cosine (+ size norm))" "(aref re at) (* cosine (- size norm))"
     qr-of-every-kind)
    ("the last reflection is skipped" "orthogonal" "(loop for step from (1- (length factors)) downto 0" "(loop for step from (- (length factors) 2) downto 0"
     qr-of-every-kind qr-properties)
    ("R's diagonal may be negative" "orthogonal" "(setf (aref (matrix-re r) (+ j (* j n))) size)" "(setf (aref (matrix-re r) (+ j (* j n))) (- size))"
     qr-of-every-kind qr-known)
    ("LQ gives the factors of the transpose" "orthogonal" "(defun negated (x)
  \"The parts X negated, without making -0.0 of 0; NIL for NIL.\"
  (when x (map-into (make-parts (length x)) (lambda (y) (- 0d0 y)) x)))" "(defun negated (x) (when x (copy-seq x)))" qr-of-every-kind)
    ("a bond may have a name that is taken" "orthogonal" "(when (find-index bond indices)" "(when nil" qr-errors)
    ;; SVD
    ("a rotation reaches only one factor" "singular-values" "              (rotate-pair turns p q c s cosine sine)
" "" svd-of-every-kind)
    ("a rotation has the wrong angle" "singular-values" "(s (* c tangent))" "(s (* c tangent 1.000001d0))" svd-of-every-kind)
    ("the phase of a complex pair is left out" "singular-values" "      (turn-phase re im q m cosine sine)
" "" svd-of-every-kind)
    ("the values aren't sorted" "singular-values" "(stable-sort (counting n) #'> :key (lambda (j) (aref norms j)))" "(counting n)"
     svd-of-every-kind chosen-singular-values)
    ("the rotations stop too soon" "singular-values" "'double-float))) +unit+)) (cosine 0d0))" "'double-float))) 1d-9)) (cosine 0d0))"
     svd-of-every-kind closed-form)
    ("the rotations stop at the square root of N alone" "singular-values" "(+ 4 (sqrt" "(+ 0 (sqrt" stubborn-matrix)
    ("the values are off by 1e-10 of themselves" "singular-values" "(map-into norms #'sqrt norms)"
     "(map-into norms (lambda (x) (* (sqrt x) (+ 1 1d-10))) norms)" closed-form chosen-singular-values)
    ("a zero column stays zero" "singular-values" "        (fill-column matrix j done)
" "" zero-tensor svd-of-every-kind)
    ("a column filled in isn't made orthogonal" "singular-values" "(loop repeat 2
          do" "(loop repeat 0
          do" svd-of-every-kind)
    ("short columns aren't cleared" "singular-values" "(when (< norm +shortest-squared+)" "(when nil" svd-near-the-floor)
    ("the limit on sweeps is ignored" "singular-values" "loop for sweep from 1 to maximum-sweeps" "loop for sweep from 1 to (max 30 maximum-sweeps)"
     too-few-sweeps)
    ;; Truncation
    ("the norm reported is of the values kept" "singular-values" "(lost (norm-of (subseq values keep) dropped))"
     "(lost (norm-of (subseq values 0 keep) dropped))" reported-error)
    ("the weight isn't divided by the whole" "singular-values" "(ratio (/ dropped whole))" "(ratio dropped)" reported-error truncating-again)
    ("a weight at the limit isn't allowed" "singular-values" "(if (<= weight limit)" "(if (< weight limit)" truncated-ranks)
    ("the limit on the bond is off by one" "singular-values" "(min keep maximum-bond)" "(min keep (1+ maximum-bond))" truncated-ranks)
    ("the limit on the weight wins over the bond" "singular-values" "(when maximum-bond" "(when (and maximum-bond (= keep count))" truncated-ranks)
    ("the tie tolerance is ignored" "singular-values" "        (when tie-tolerance
" "        (when nil
" truncated-ranks ties)
    ("a tie may leave nothing" "singular-values" "(when fewer (setf keep fewer))" "(setf keep (or fewer 1))" ties)
    ("a parted tie isn't reported" "singular-values" "(values keep (parts-tie-p keep (or tie-tolerance 1d-10)))" "(values keep nil)" ties)
    ("what was dropped before is forgotten" "singular-values" "(or (scaled-back dropped (- exponent)) 0d0) split-tie-p" "0d0 split-tie-p"
     truncating-again)
    ("SINGULAR-VALUES gives the vector itself" "singular-values" "(copy-seq (slot-value decomposition 'values))" "(slot-value decomposition 'values)"
     svd-independent-results)
    ("limits aren't checked" "singular-values" "(unless (or (null value) (typep value type))" "(when nil" svd-errors))
  "The breaks.  Each is a description, the name of a file of src/, the text to
replace, which must occur there once, the text to put in its place, and the
names of the tests aimed at it.")

(defparameter *sources*
  '("package" "conditions" "generic-interface" "arithmetic" "tensors" "orthogonal" "singular-values" "cl-dmrg")
  "The names of the files of src/, in order.")

(defun source (name)
  "The text of the source file NAME."
  (uiop:read-file-string (asdf:system-relative-pathname "cl-dmrg" (format nil "src/~A.lisp" name))))

(defun edited (name old new)
  "The text of the source file NAME with OLD, which must occur once, replaced by
NEW."
  (let* ((text (source name)) (at (search old text)))
    (unless at (error "~S isn't in ~A.lisp" old name))
    (when (search old text :start2 (1+ at)) (error "~S is in ~A.lisp twice" old name))
    (concatenate 'string (subseq text 0 at) new (subseq text (+ at (length old))))))

(defun load-text (text)
  "Load TEXT as a source file, without its warnings."
  (handler-bind ((warning #'muffle-warning))
    (let ((*error-output* (make-broadcast-stream)) (*package* *package*))
      (with-input-from-string (in text) (load in)))))

(defun failures (tests)
  "The names of those of TESTS, or of a suite, that fail."
  (loop for result in (report-results (run tests :print nil))
        when (member (result-status result) '(:failed :errored)) collect (result-name result)))

(let ((unnoticed 0))
  (loop for (description name old new . tests) in *breaks*
        do (load-text (edited name old new))
           (let ((failed (failures tests)))
             (format t "~&~:[UNNOTICED~;caught~]: ~A~@[ (~(~{~A~^, ~}~))~]~%" failed description failed)
             (unless failed (incf unnoticed)))
           (let ((stray (find-symbol "STRAY" '#:cl-dmrg/tensors))) (when stray (unexport stray '#:cl-dmrg/tensors)))
           (map nil (lambda (name) (load-text (source name))) *sources*))
  (let ((failed (failures '(all))))
    (format t "~&BREAKS: ~D, ~D unnoticed; with the source restored, ~:[every test passes~;these fail: ~:*~{~A~^, ~}~]~%"
            (length *breaks*) unnoticed failed)
    (uiop:quit (if (or failed (plusp unnoticed)) 1 0))))
