;;;; src/measurements.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; What a matrix product state says: its entries, overlaps, means, correlations
;;;; and entanglement.

(in-package #:cl-dmrg/states)

;;; ------------------------------------------------------------------
;;; Going along a chain

(defun bra-name (k)
  "The name of the bond to the left of site K in the state that is conjugated."
  (list :bra k))

(defun bra-tensor (tensor k &key joined-left joined-right)
  "The conjugate of TENSOR, that of site K, with its bonds renamed as the bra's, but
for one that is to be summed with the ket's: the left one with JOINED-LEFT, and the
right one with JOINED-RIGHT."
  (apply #'rename-indices (conjugate-entries tensor)
         (append (unless joined-left (list (bond-name k) (bra-name k)))
                 (unless joined-right (list (bond-name (1+ k)) (bra-name (1+ k)))))))

(defun applied (operator tensor k)
  "TENSOR, that of site K, with OPERATOR applied to the site: a tensor with the
indices :OUT and (:SITE K), or NIL for the identity."
  (if operator (rename-indices (contract operator tensor) :out (site-name k)) tensor))

(defun joined-to (sum ket bra)
  "The contraction of SUM, or of nothing when it is NIL, with the tensors KET and BRA
of one site."
  (contract (if sum (contract sum ket) ket) bra))

(defmethod inner-product ((bra matrix-product-state) (ket matrix-product-state))
  "From site 0 to the last, with the power of two of the sum kept apart."
  (unless (= (site-count bra) (site-count ket))
    (argument-fail 'inner-product 'bra-and-ket (list bra ket) "two states with the same number of sites"))
  (loop for a in (site-dimensions bra) for b in (site-dimensions ket) for k from 0
        do (unless (= a b)
             (error 'index-mismatch :operator 'inner-product :index (site-name k) :expected a :actual b)))
  (let ((sum nil) (exponent 0))
    (flet ((scaled (tensor)
             (multiple-value-bind (tensor e) (without-exponent tensor) (incf exponent e) tensor)))
      (loop for a across (tensors bra) for b across (tensors ket) for k from 0
            do (setf sum (scaled (joined-to sum (scaled b)
                                            (bra-tensor (scaled a) k :joined-left (zerop k)
                                                                     :joined-right (= (1+ k) (site-count bra))))))))
    (flet ((part (x) (or (scaled-back x exponent) (range-fail 'inner-product))))
      (let ((value (element sum)))
        (if (complexp value) (complex (part (realpart value)) (part (imagpart value))) (part value))))))

;;; ------------------------------------------------------------------
;;; Entries

(defmethod amplitude ((state matrix-product-state) outcome)
  "The product of the matrices that OUTCOME picks."
  (let ((dimensions (site-dimensions state)))
    (unless (and (or (vectorp outcome) (proper-list-p outcome)) (= (length outcome) (length dimensions))
                 (every (lambda (i dimension) (and (integerp i) (< -1 i dimension))) outcome dimensions))
      (argument-fail 'amplitude 'outcome outcome "a sequence of one integer from 0 for each site, below its dimension"))
    (let ((sum (make-tensor (list (list (bond-name 0) 1)) :initial-element 1)) (exponent 0))
      (loop for tensor across (tensors state) for value in (coerce outcome 'list) for dimension in dimensions for k from 0
            for picked = (make-tensor (list (list (site-name k) dimension)))
            do (setf (element picked value) 1)
               (multiple-value-bind (scaled e) (without-exponent (contract sum (contract picked tensor)))
                 (setf sum scaled)
                 (incf exponent e)))
      (element (with-exponent 'amplitude sum exponent) 0))))

(defmethod dense-vector ((state matrix-product-state))
  "The contraction of all tensors."
  (let ((size (reduce #'* (site-dimensions state))))
    (unless (< size (min array-dimension-limit array-total-size-limit))
      (argument-fail 'dense-vector 'state state "a state with no more entries than an array can have"))
    (multiple-value-bind (re im) (tensor-parts (reduce #'contract (tensors state)))
      (if im
          (let ((vector (make-array size :element-type '(complex double-float) :initial-element #C(0d0 0d0))))
            (dotimes (i size vector) (setf (aref vector i) (complex (aref re i) (aref im i)))))
          ;; For one site, these are the state's own.
          (copy-seq re)))))

;;; ------------------------------------------------------------------
;;; Means

(defun unit-tensors (operator state)
  "The tensors of STATE divided by its norm, in a fresh vector.  Signals
ARGUMENT-ERROR from OPERATOR when that is 0."
  (tensors (with-unit-norm operator state)))

(defun operator-tensor (operator name value dimension k)
  "VALUE, an operator that is the argument NAME of OPERATOR, for the site K of
DIMENSION, as a tensor with the indices :OUT and (:SITE K)."
  (tensor-of operator name value (list (list :out dimension) (list (site-name k) dimension))))

(defmethod expectation-value ((state matrix-product-state) operators)
  "From the first of the sites to the last, with the centre at the first."
  (unless (and (proper-list-p operators)
               (every (lambda (item) (and (proper-list-p item) (= (length item) 2))) operators))
    (argument-fail 'expectation-value 'operators operators "a list of lists (site operator)"))
  (let ((places (mapcar #'first operators)))
    (dolist (site places) (check-site 'expectation-value site state))
    (unless (= (length places) (length (remove-duplicates places)))
      (argument-fail 'expectation-value 'operators operators "operators at different sites"))
    (if (null operators)
        (progn (unit-tensor 'expectation-value state) 1d0)
        (let* ((low (reduce #'min places)) (high (reduce #'max places)) (sum nil)
               (tensors (unit-tensors 'expectation-value (sweep 'expectation-value state low nil))))
          (loop for k from low to high
                for tensor = (aref tensors k) for item = (assoc k operators)
                for operator = (when item (operator-tensor 'expectation-value 'operators (second item) (dimension-of tensor 1) k))
                do (setf sum (joined-to sum (applied operator tensor k)
                                        (bra-tensor tensor k :joined-left (= k low) :joined-right (= k high)))))
          (element sum)))))

(defmethod correlations ((state matrix-product-state) a b &key (sites nil sites-p))
  "A row and a column at a time, with the centre at the site they start from."
  (let ((sites (if sites-p sites (loop for k below (site-count state) collect k))))
    (unless (and (proper-list-p sites) (= (length sites) (length (remove-duplicates sites))))
      (argument-fail 'correlations 'sites sites "a list of different sites"))
    (dolist (site sites) (check-site 'correlations site state))
    (let* ((count (length sites)) (result (make-array (list count count) :initial-element 0d0)) (dimensions (site-dimensions state))
           (places (sort (loop for site in sites for i from 0 collect (cons site i)) #'< :key #'car))
           (last (reduce #'max sites :initial-value 0)))
      (flet ((tensor (name value k) (operator-tensor 'correlations name value (nth k dimensions) k)))
        (loop for ((site . i) . later) on places
              do (setf state (sweep 'correlations state site nil))
                 (let* ((tensors (unit-tensors 'correlations state)) (centre (aref tensors site))
                        (first-a (applied (tensor 'a a site) centre site)) (first-b (applied (tensor 'b b site) centre site)))
                   (flet ((run (first name value put)
                            ;; FIRST is the centre's tensor with one operator applied;
                            ;; PUT gets the mean with the other at each later site.
                            (loop with sum = (joined-to nil first (bra-tensor centre site :joined-left t))
                                  for k from (1+ site) to last
                                  for tensor = (aref tensors k) for place = (assoc k later)
                                  do (when place
                                       (funcall put (cdr place)
                                                (element (joined-to sum (applied (tensor name value k) tensor k)
                                                                    (bra-tensor tensor k :joined-right t)))))
                                     (when (< k last) (setf sum (joined-to sum tensor (bra-tensor tensor k)))))))
                     (setf (aref result i i)
                           (element (joined-to nil (applied (tensor 'a a site) first-b site)
                                               (bra-tensor centre site :joined-left t :joined-right t))))
                     (when later
                       (run first-a 'b b (lambda (j mean) (setf (aref result i j) mean)))
                       (run first-b 'a a (lambda (j mean) (setf (aref result j i) mean))))))))
      result)))

;;; ------------------------------------------------------------------
;;; Entanglement

(defun schmidt-values-at-centre (operator state)
  "The Schmidt values of STATE divided by its norm, at the cut to the left of its
centre."
  (singular-values (svd (unit-tensor operator state) (list (bond-name (orthogonality-centre state))))))

(defun entropy-of (values)
  "Minus the sum of P ln P, where P are the squares of VALUES over their sum."
  (flet ((square (x) (if (< x 1d-150) 0d0 (* x x))))
    (let ((whole (reduce #'+ values :key #'square)))
      ;; Subtracted from 0, since the negative of 0 would be -0.0.
      (- 0d0 (loop for x across values
                   for p = (/ (square x) whole)
                   sum (if (zerop p) 0d0 (* p (log p))))))))

(defmethod schmidt-values ((state matrix-product-state) cut)
  "The singular values of the tensor to the right of CUT, with the centre there."
  (check-cut 'schmidt-values cut state)
  (schmidt-values-at-centre 'schmidt-values (sweep 'schmidt-values state cut nil)))

(defmethod entanglement-entropy ((state matrix-product-state) cut)
  "From the Schmidt values at CUT."
  (check-cut 'entanglement-entropy cut state)
  (entropy-of (schmidt-values-at-centre 'entanglement-entropy (sweep 'entanglement-entropy state cut nil))))

(defmethod entanglement-entropies ((state matrix-product-state))
  "With the centre going once along the chain."
  (unit-tensor 'entanglement-entropies state)
  (loop for cut from 1 below (site-count state)
        do (setf state (sweep 'entanglement-entropies state cut nil))
        collect (entropy-of (schmidt-values-at-centre 'entanglement-entropies state))))
