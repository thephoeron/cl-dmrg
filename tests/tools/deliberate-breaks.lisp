;;;; tests/tools/deliberate-breaks.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Shows that the tests can fail.  Each break replaces a piece of a source file
;;;; by something wrong, loads the result, and runs the tests aimed at it, at
;;;; least one of which must fail; then the real source is loaded again.  Prints
;;;; a line for each break, and exits 1 if any goes unnoticed.  Run it from any
;;;; directory, the whole or, to run several at once, the second part of four:
;;;;
;;;;   sbcl --non-interactive --load tests/tools/deliberate-breaks.lisp
;;;;   BREAKS_PART=2/4 sbcl --non-interactive --load tests/tools/deliberate-breaks.lisp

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
    ("limits aren't checked" "singular-values" "(unless (or (null value) (typep value type))" "(when nil" svd-errors)
    ;; Random numbers
    ("the run is ignored" "random" "(logior seed (ash run +seed-bits+))" "(progn run seed)" sources-known)
    ("a source has fewer bits" "random" "(logior (ash high 26) low)" "(ash high 26)" sources-known)
    ("a source's numbers aren't checked" "random" "(<= 0 number) (< number 1)" "t" source-errors)
    ("a source may be anything" "random" "(unless (or (functionp source) (and source (symbolp source) (fboundp source)))" "(when nil" source-errors)
    ("deviates are uniform, not normal" "random" "(* radius (cos" "(progn radius (cos" random-states-uniform)
    ("deviates are all positive" "random" "(* radius (cos (* 2 (coerce pi" "(* radius (cos (* 1/2 (coerce pi" random-states-uniform)
    ;; Canonical forms
    ("the centre is recorded one site off" "states" "(values (make-instance 'matrix-product-state :tensors tensors :centre site) lost tie-p)"
     "(values (make-instance 'matrix-product-state :tensors tensors :centre (max 0 (1- site))) lost tie-p)" moving-the-centre)
    ("the rest of a tensor isn't handed on to the left" "states" "(rename-indices (contract (aref tensors (1- k)) rest) :carry bond)"
     "(aref tensors (1- k))" states-from-tensors)
    ("the rest of a tensor isn't handed on to the right" "states" "(rename-indices (contract rest (aref tensors (1+ k))) :carry bond)"
     "(aref tensors (1+ k))" moving-the-centre)
    ("the singular values are left out going left" "states"
     "(scaled-rows (permute-indices (left-factor factors) (list :carry bond)) (singular-values factors) operator)" "(left-factor factors)"
     truncating-every-bond)
    ("the singular values are left out going right" "states" "(scaled-rows (right-factor factors) (singular-values factors) operator)"
     "(right-factor factors)" truncating-some-bonds)
    ("the weights are simply added" "states" "(incf lost (* (- 1 lost) weight))" "(incf lost weight)" truncating-every-bond truncating-some-bonds)
    ("the bonds are truncated away from the centre" "states" "(sweep 'truncate-bonds state (1- (site-count state)) nil) 0 limits)"
     "(make-instance 'matrix-product-state :tensors (tensors state) :centre (1- (site-count state))) 0 limits)" truncating-every-bond)
    ("a parted tie isn't passed on" "states" "(when parted-p (setf tie-p t))" "parted-p" truncating-known)
    ("a parted tie isn't passed on from a vector" "states" "(when (svd-split-tie-p factors) (setf tie-p t))" "(svd-split-tie-p factors)" truncating-known)
    ("a tie tolerance lifts the limit on the bond" "states" "(list :maximum-bond maximum-bond" "(list :maximum-bond (unless tie-tolerance maximum-bond)" truncating-known)
    ("the tie tolerance isn't passed on" "states" ":tie-tolerance tie-tolerance)))" ":tie-tolerance nil)))" limits-known)
    ("TRUNCATE-BONDS ignores the limit on the weight" "states" "(limits-list 'truncate-bonds maximum-bond maximum-discarded-weight tie-tolerance)"
     "(progn maximum-discarded-weight (limits-list 'truncate-bonds maximum-bond nil tie-tolerance))" limits-known)
    ("TRUNCATE-BONDS doesn't normalise" "states" "(if normalize (with-unit-norm 'truncate-bonds truncated) truncated)" "(progn normalize truncated)"
     truncating-known)
    ("MOVE-CENTRE doesn't normalise" "states" "(if normalize (with-unit-norm 'move-centre moved) moved)" "(progn normalize moved)" truncating-known)
    ("a site isn't checked" "states" "(and (integerp site) (< -1 site (site-count state)))" "(integerp site)" state-errors)
    ;; Making states
    ("the exponents taken out are forgotten" "states" "(with-exponent operator (aref tensors 0) exponent)" "(aref tensors 0)" states-from-tensors)
    ("no exponent is taken out on the way" "states" "               (take-exponent (1- k))" "               k" ends-of-the-range)
    ("a norm that is too large passes" "states" "(unless (scaled-back (norm scaled) exponent) (range-fail operator))" "(list scaled exponent operator)"
     ends-of-the-range)
    ("bonds that don't agree aren't noticed" "states" "do (unless (= (dimension-of a 2) (dimension-of b 0))" "do (unless t" state-errors)
    ("a dense vector has its sites in reverse" "states" "for k from (1- n) above 0 for dimension in (reverse dimensions)
          do (setf left (/ left dimension))
             (let ((factors" "for k from (1- n) above 0 for dimension in dimensions
          do (setf left (/ left dimension))
             (let ((factors" dense-round-trip)
    ("a vector keeps values that are zero but for rounding" "states" "(maximum-discarded-weight 1d-28)" "maximum-discarded-weight" needed-bonds)
    ("the loss of a dense vector is the last weight" "states" "(incf lost (* (- 1 lost) (discarded-weight factors)))"
     "(setf lost (discarded-weight factors))" dense-round-trip)
    ("a random state's bonds may be too large" "states" "(min maximum-bond left (* dimension right))" "(min maximum-bond (* dimension right))" random-states)
    ("a real random state is asked for in vain" "states" "((equal element-type 'double-float) nil)" "((equal element-type 'double-float) t)" random-states)
    ("SITE-TENSOR hands out the tensor itself" "states" "(rename-indices (aref (tensors state) site)))" "(aref (tensors state) site))"
     states-do-not-change)
    ("moving the centre changes the state it was given" "states"
     "(let ((tensors (copy-seq (tensors state))) (centre (orthogonality-centre state)) (lost 0d0) (tie-p nil))"
     "(let ((tensors (tensors state)) (centre (orthogonality-centre state)) (lost 0d0) (tie-p nil))" states-do-not-change)
    ("SCALE changes the state it was given" "states" "(let ((tensors (copy-seq (tensors state))) (centre (orthogonality-centre state)))"
     "(let ((tensors (tensors state)) (centre (orthogonality-centre state)))" states-do-not-change)
    ("the zero state can be normalised" "states" "(when (zerop (norm scaled))
      (argument-fail operator 'state state \"a state whose norm is not 0\"))" "(when (zerop (norm scaled)) (setf scaled (add scaled (make-tensor (indices scaled) :initial-element 1))))"
     zero-states)
    ;; Measurements
    ("an overlap conjugates its second state" "measurements" "(joined-to sum (scaled b)
                                            (bra-tensor (scaled a) k" "(joined-to sum (scaled a)
                                            (bra-tensor (scaled b) k" overlaps)
    ("an overlap's power of two is forgotten" "measurements" "(tensor e) (without-exponent tensor) (incf exponent e) tensor)))
      (loop for a across" "(tensor e) (without-exponent tensor) (progn e tensor))))
      (loop for a across" overlaps)
    ("an overlap is summed without scaling" "measurements" "(multiple-value-bind (tensor e) (without-exponent tensor) (incf exponent e) tensor)))
      (loop for a across" "tensor))
      (loop for a across" long-overlaps)
    ("states of other chains have an overlap" "measurements" "        do (unless (= a b)
             (error 'index-mismatch :operator 'inner-product" "        do (when nil
             (error 'index-mismatch :operator 'inner-product" overlap-errors)
    ("an operator is transposed" "measurements" "(list (list :out dimension) (list (site-name k) dimension))"
     "(list (list (site-name k) dimension) (list :out dimension))" means means-known)
    ("the norm isn't divided out of a mean" "measurements" "(unit-tensors 'expectation-value (sweep 'expectation-value state low nil))"
     "(tensors (sweep 'expectation-value state low nil))" means)
    ("the centre isn't at the first operator" "measurements" "(unit-tensors 'expectation-value (sweep 'expectation-value state low nil))"
     "(unit-tensors 'expectation-value state)" means)
    ("two operators may be at one site" "measurements" "(unless (= (length places) (length (remove-duplicates places)))" "(unless t" mean-errors)
    ("A and B are exchanged below the diagonal" "measurements" "(run first-b 'a a (lambda (j mean) (setf (aref result j i) mean)))"
     "(run first-a 'b b (lambda (j mean) (setf (aref result j i) mean)))" correlations-exact)
    ("A and B are exchanged at one site" "measurements" "(applied (tensor 'a a site) first-b site)" "(applied (tensor 'b b site) first-a site)"
     correlations-exact)
    ("cut K is taken for cut K + 1" "measurements" "(schmidt-values-at-centre 'schmidt-values (sweep 'schmidt-values state cut nil))"
     "(schmidt-values-at-centre 'schmidt-values (sweep 'schmidt-values state (max 1 (1- cut)) nil))" entanglement-known)
    ("entropies are in bits" "measurements" "(* p (log p))" "(* p (log p 2))" entanglement-known)
    ("entropies come from the values, not their squares" "measurements" "(if (< x 1d-150) 0d0 (* x x))" "x" entanglement-known)
    ("a cut may be at the end" "states" "(< 0 cut (site-count state))" "(<= 0 cut (site-count state))" cut-errors)
    ("an amplitude's outcome isn't checked" "measurements" "(and (integerp i) (< -1 i dimension))" "(integerp i)" mean-errors)
    ("the last cut's entropy is left out" "measurements" "(loop for cut from 1 below (site-count state)" "(loop for cut from 1 below (1- (site-count state))" entanglement-known)
    ("a mean moves the centre in place" "measurements" "(sweep 'expectation-value state low nil)"
     "(let ((moved (sweep 'expectation-value state low nil))) (replace (tensors state) (tensors moved)) moved)" states-do-not-change)
    ("correlations move the centre in place" "measurements" "(setf state (sweep 'correlations state site nil))"
     "(replace (tensors state) (tensors (setf state (sweep 'correlations state site nil))))" states-do-not-change)
    ("DENSE-VECTOR hands out a tensor's own entries" "measurements" "(copy-seq re)" "re" states-do-not-change)
    ;; Sampling
    ("a number at an edge falls below it" "sampling" "(when (< mark sum) (return i))" "(when (<= mark sum) (return i))" edges-of-intervals)
    ("probabilities aren't conditional" "sampling" "(values (aref outcome k) vector)" "(values (aref outcome k) nil)" outcomes-follow-the-numbers)
    ("the vector handed on isn't that of the value drawn" "sampling" "(start (* value length))" "(start (* (- dimension value 1) length))"
     outcomes-follow-the-numbers edges-of-intervals)
    ("the source is a little biased" "sampling" "(next-number 'draw-outcomes source)" "(expt (next-number 'draw-outcomes source) 1.1d0)" frequencies)
    ("the centre isn't at site 0" "sampling" "(unit-tensors 'draw-outcomes (sweep 'draw-outcomes state 0 nil))" "(unit-tensors 'draw-outcomes state)"
     outcomes-follow-the-numbers)
    ("a count isn't checked" "sampling" "(unless (typep count '(integer 0))" "(unless t" drawing-known))
  "The breaks.  Each is a description, the name of a file of src/, the text to
replace, which must occur there once, the text to put in its place, and the
names of the tests aimed at it.")

(defparameter *sources*
  '("package" "conditions" "generic-interface" "arithmetic" "tensors" "orthogonal" "singular-values" "random" "states"
    "measurements" "sampling" "cl-dmrg")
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

(defun breaks-to-run ()
  "The breaks in the part that the environment variable BREAKS_PART names, or all."
  (destructuring-bind (part parts) (mapcar #'parse-integer (uiop:split-string (or (uiop:getenv "BREAKS_PART") "1/1") :separator "/"))
    (loop for item in *breaks* for i from 0 when (= (mod i parts) (mod part parts)) collect item)))

(let ((unnoticed 0) (breaks (breaks-to-run)))
  (loop for (description name old new . tests) in breaks
        do (load-text (edited name old new))
           (let ((failed (failures tests)))
             (format t "~&~:[UNNOTICED~;caught~]: ~A~@[ (~(~{~A~^, ~}~))~]~%" failed description failed)
             (unless failed (incf unnoticed)))
           (let ((stray (find-symbol "STRAY" '#:cl-dmrg/tensors))) (when stray (unexport stray '#:cl-dmrg/tensors)))
           (map nil (lambda (name) (load-text (source name))) *sources*))
  (let ((failed (failures '(all))))
    (format t "~&BREAKS: ~D, ~D unnoticed; with the source restored, ~:[every test passes~;these fail: ~:*~{~A~^, ~}~]~%"
            (length breaks) unnoticed failed)
    (uiop:quit (if (or failed (plusp unnoticed)) 1 0))))
