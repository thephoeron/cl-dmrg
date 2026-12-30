;;;; tests/sampling.lisp

;;;; Copyright (c) 2026 the cl-dmrg authors: Claude (Anthropic), author,
;;;; and "the Phoeron" Colin J.E. Lupton, maintainer.
;;;; Released under the MIT License. See cl-dmrg/LICENSE for more information.

(in-package #:cl-dmrg/tests)

(defun recording (source numbers)
  "A source that gives what SOURCE does and pushes it onto the first of the list
NUMBERS."
  (lambda () (let ((number (funcall source))) (push number (first numbers)) number)))

(defun replaying (&rest numbers)
  "A source that gives NUMBERS in turn, again and again."
  (let ((rest numbers)) (lambda () (when (null rest) (setf rest numbers)) (pop rest))))

(deftest outcomes-follow-the-numbers (:suite sampling :trials 60 :evidence (:max-failure-rate 1/15)
                                      :claim "Each value drawn is the one in whose interval its random number falls, by exact probabilities given the values before it")
  (with-factors ((sites (integers 1 6)) (complex (booleans)) (seed (seeds)))
    (let* ((prng (make-prng seed)) (state (some-state prng :sites sites :complex complex)) (dimensions (site-dimensions state))
           (entries (exact-matrix-entries (exact-state state))) (numbers (list '()))
           (outcomes (with-strict-floats (draw-outcomes state 5 (recording (make-random-source seed) numbers)))) (numbers (reverse (first numbers))))
      (expect-equal (* 5 sites) (length numbers) :description "one number for each site")
      (dolist (outcome outcomes)
        (let ((start 0) (length (array-dimension entries 0)))
          (expect-equal sites (length outcome))
          (flet ((mass (start length) (loop for i from start below (+ start length) sum (let ((x (aref entries i 0))) (+ (expt (realpart x) 2) (expt (imagpart x) 2))))))
            (loop for value across outcome for dimension in dimensions
                  do (let* ((whole (mass start length)) (part (/ length dimension)) (number (pop numbers))
                            (below (quotient (mass start (* value part)) whole)) (upto (quotient (mass start (* (1+ value) part)) whole)))
                       (expect (and (< below upto) (<= (- below 1d-12) number (+ upto 1d-12))) (format nil "~S is from ~S to ~S" number below upto))
                       (incf start (* value part))
                       (setf length part)))))))))

(deftest edges-of-intervals (:suite sampling :claim "A number at an edge falls in the interval above it, and values of probability 0 are never drawn, whatever the numbers")
  (let ((even (product-state '((1 1)))) (top (- 1 (scale-float 1d0 -53))))
    (flet ((draw (state &rest numbers) (coerce (first (with-strict-floats (draw-outcomes state 1 (apply #'replaying numbers)))) 'list)))
      (expect-equal '(1) (draw even 0.5d0))
      (expect-equal '(0) (draw even (- 0.5d0 (scale-float 1d0 -54))))
      (expect-equal '(0) (draw even 0d0))
      (expect-equal '(1) (draw even top))
      (dolist (number (list 0d0 0.3d0 0.5d0 top))
        (expect-equal '(1 0 2 1) (draw (product-state '((0 1) (1 0) (0 0 3 0) (0 2 0))) number)))
      (let ((ghz (matrix-product-state-from-vector (ghz-vector 5) '(2 2 2 2 2))))
        (expect-equal '(0 0 0 0 0) (draw ghz 0d0))
        (expect-equal '(1 1 1 1 1) (draw ghz top))
        (expect-equal '(0 0 0 0 0) (draw ghz 0.4d0 top) :description "what comes first decides the rest")
        (expect-equal '(1 1 1 1 1) (draw ghz 0.6d0 0d0)))
      (expect-equal '(1 0 0 1) (draw (singlets 2) top 0d0 0d0 top)))))

(deftest frequencies (:suite sampling :claim "The 16 outcomes of 4 sites come as often as their probabilities say in 10000 draws, seed 7, by binomial tails at 1e-6 in all")
  (let* ((state (random-matrix-product-state '(2 2 2 2) 3 (make-random-source 6))) (dense (dense-vector state)) (counts (make-array 16 :initial-element 0)))
    (dolist (outcome (draw-outcomes state 10000 (make-random-source 7)))
      (incf (aref counts (reduce (lambda (a b) (+ (* 2 a) b)) outcome))))
    (dotimes (i 16)
      (expect (plausible-count-p (aref counts i) 10000 (expt (abs (aref dense i)) 2) 16)
              (format nil "outcome ~D came ~D times, with probability ~,4F" i (aref counts i) (expt (abs (aref dense i)) 2))))))

(deftest drawing-known (:suite sampling :claim "DRAW-OUTCOMES gives as many fresh vectors as asked for, the same for the same seed, and rejects a count that isn't one")
  (let ((state (move-centre (scale (singlets 2) 5) 2)))
    (expect-equal '() (draw-outcomes state 0 (make-random-source 1)))
    (let ((outcomes (draw-outcomes state 200 (make-random-source 1))))
      (expect-equal 200 (length outcomes))
      (expect-equal 200 (length (remove-duplicates outcomes :test #'eq)))
      (expect (every (lambda (o) (and (/= (aref o 0) (aref o 1)) (/= (aref o 2) (aref o 3)))) outcomes) "singlets")
      (expect (equalp outcomes (draw-outcomes state 200 (make-random-source 1)))))
    (dolist (bad '(-1 1.0 nil)) (expect-argument-error (count draw-outcomes) (draw-outcomes state bad (make-random-source 1))))))
