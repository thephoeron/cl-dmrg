;;;; src/sampling.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

;;;; Drawing outcomes of a measurement of every site.
;;;;
;;;; With the centre at site 0, the tensors after a site add nothing to the
;;;; probabilities of its outcomes.  So the outcomes are drawn one by one from the
;;;; left, each given those before it, and every sample is independent (A. J.
;;;; Ferris and G. Vidal, Phys. Rev. B 85, 165146, 2012).

(in-package #:cl-dmrg/states)

(defun chosen (weights number)
  "The position in the vector WEIGHTS, which aren't all 0, where NUMBER, from 0 up to
but not 1, falls when they are laid end to end and scaled to the length 1."
  (let ((mark (* number (reduce #'+ weights))) (sum 0d0) (last nil))
    (dotimes (i (length weights) last)
      ;; A weight of 0 is never chosen, not even if rounding should put the mark at
      ;; the very end.
      (when (plusp (aref weights i))
        (setf last i)
        (incf sum (aref weights i))
        (when (< mark sum) (return i))))))

(defun drawn-value (vector tensor k source)
  "Draw the outcome of site K, whose TENSOR has all of the norm once its left bond is
contracted with VECTOR.  Returns the outcome, and the vector for the next site."
  (let* ((rows (without-exponent (contract vector tensor))) (dimension (dimension-of rows 0)) (length (dimension-of rows 1))
         (weights (make-parts dimension)))
    (multiple-value-bind (re im) (tensor-parts rows)
      (dotimes (i dimension) (setf (aref weights i) (squared-norm re im (* i length) length)))
      (let* ((value (chosen weights (next-number 'draw-outcomes source))) (start (* value length)) (norm (sqrt (aref weights value))))
        (flet ((row (parts)
                 (when parts
                   (let ((row (subseq parts start (+ start length)))) (divide-column row 0 length norm) row))))
          (values value (dense-tensor-from (list (make-index (bond-name (1+ k)) length)) (row re) (row im))))))))

(defmethod draw-outcomes ((state matrix-product-state) count source)
  "Each outcome costs a contraction of a vector with every tensor."
  (unless (typep count '(integer 0)) (argument-fail 'draw-outcomes 'count count "an integer from 0"))
  (check-source 'draw-outcomes source)
  (let ((tensors (unit-tensors 'draw-outcomes (sweep 'draw-outcomes state 0 nil)))
        (start (make-tensor (list (list (bond-name 0) 1)) :initial-element 1)))
    (loop repeat count
          collect (let ((vector start) (outcome (make-array (length tensors))))
                    (dotimes (k (length tensors) outcome)
                      (setf (values (aref outcome k) vector) (drawn-value vector (aref tensors k) k source)))))))
