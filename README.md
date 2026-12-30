# cl-dmrg

A portable Common Lisp library, under construction, of matrix product states
and operators for quantum many-body problems. It is to approximate the ground
states of one-dimensional systems (spin chains, Hubbard models, small
molecules) with the density matrix renormalization group (DMRG), and their
time evolution with time-evolving block decimation (TEBD), in floating
point with controlled truncation. It is to build Hamiltonians as matrix product
operators from sums of local terms, such as Pauli strings. It is meant for
systems beyond the reach of a dense state vector, and as the approximate
counterpart of the exact tensor trains in
[hyperlattices](https://github.com/thephoeron/hyperlattices) and
[open-blackfire](https://github.com/thephoeron/open-blackfire).

**Status: 0.0.2, not released.** Two of seven milestones are written: tensors
with named indices and their decompositions, and matrix product states with
truncation, measurements and sampling. There are no operators for Hamiltonians
yet, and no DMRG.

- [CHANGELOG.md](CHANGELOG.md): what each version adds.
- [PITCH.md](PITCH.md): the approved pitch, with the design, scope,
  portability approach, assumptions and the sources checked so far.
- [BUILD-PLAN.md](BUILD-PLAN.md): the implementation plan as milestones,
  features and tasks, with the decisions still open.
- [notes/M1-PLAN.md](notes/M1-PLAN.md) and
  [notes/m1-measurements.md](notes/m1-measurements.md): the plan of the first
  milestone, and what was measured.
- [notes/M2-PLAN.md](notes/M2-PLAN.md) and
  [notes/m2-measurements.md](notes/m2-measurements.md): the same for the
  second.
- [SURVEY.md](SURVEY.md): the novelty survey (metadata only) of prior art
  in Common Lisp and other languages.

## Example

cl-dmrg isn't in Quicklisp. Clone it where ASDF finds it, such as
`~/quicklisp/local-projects/`, and load the system `cl-dmrg` with Quicklisp,
which has the one library it depends on,
[cl-isaac](https://github.com/thephoeron/cl-isaac).

First, tensors:

```lisp
(defpackage #:demo (:use #:cl #:cl-dmrg))
(in-package #:demo)

;; Two spins in the singlet state, with an index for each.
(defparameter *singlet*
  (let ((x (/ (sqrt 2d0))))
    (make-tensor '((a 2) (b 2)) :initial-contents `((0 ,x) (,(- x) 0)))))

;; The density matrix of the first spin: contract over B, the shared name.
(contract *singlet* (rename-indices *singlet* 'a 'a*))
;; => #<REAL-TENSOR (A 2) (A* 2)>, half the identity matrix

;; Its Schmidt values, between A and B.
(singular-values (svd *singlet* '(a)))
;; => #(0.7071067811865475d0 0.7071067811865475d0)

;; Keep one of them.  Half the weight is lost, and the two were tied.
(let ((cut (svd *singlet* '(a) :maximum-bond 1)))
  (list (discarded-weight cut) (svd-split-tie-p cut)))
;; => (0.5000000000000001d0 T)
```

Then states. This one has 2⁴⁰ entries, and is stored in about 300 numbers:

```lisp
;; 40 spins of which one is flipped, no matter which: the W state.  The bonds
;; say whether the flip is still to come, 0, or has been, 1.
(defparameter *w*
  (flet ((site (left right contents)
           (make-tensor `((left ,left) (spin 2) (right ,right)) :initial-contents contents)))
    (normalize (make-matrix-product-state
                (append (list (site 1 2 '(((1 0) (0 1)))))
                        (loop repeat 38 collect (site 2 2 '(((1 0) (0 1)) ((0 1) (0 0)))))
                        (list (site 2 1 '(((0) (1)) ((1) (0))))))))))
*w*
;; => #<MATRIX-PRODUCT-STATE 40 sites, bond 2, centre 0>

;; The mean of Z at site 3, and of X at site 3 times X at site 20.
(expectation-value *w* '((3 ((1 0) (0 -1)))))
;; => 0.9500000000000002d0
(expectation-value *w* '((3 ((0 1) (1 0))) (20 ((0 1) (1 0)))))
;; => 0.05000000000000006d0

;; The entropy between the first 20 sites and the rest is log 2.
(entanglement-entropy *w* 20)
;; => 0.6931471805599453d0

;; Measure every spin, once.  The seed settles where the flip is found.
(position 1 (first (draw-outcomes *w* 1 (make-random-source 42))))
;; => 1
```

The last digits may differ on another Lisp. Every exported symbol has a
docstring.

## Implementations

The test suite of 77 tests passes on these, on x86-64 Linux:

| Implementation | Version | Result |
| --- | --- | --- |
| SBCL | 2.7.0 | passes |
| Clozure CL | 1.14 | passes |
| ECL | 21.2.1 | passes |
| ABCL | 1.10.0, on Java 25 | passes |
| Clasp | 3.0.1-432-g90f0ff882 | passes |
| CLISP | 2.49.93+ | passes |
| CMUCL | 21f | passes |
| LispWorks | | not run yet |

LispWorks runs come at the end of the build plan.

## Tests

The tests use [cl-falsify](https://github.com/thephoeron/cl-falsify), which
Quicklisp has.

```lisp
(ql:quickload "cl-dmrg/tests")
(asdf:test-system "cl-dmrg")
```

They check results against exact integer arithmetic. The files in
[tests/tools](tests/tools) measure the tests and the library, on SBCL:
`deliberate-breaks.lisp` damages the library in 109 ways, each of which a test
must catch, `coverage.lisp` reports the branches reached, `convergence.lisp` looks
for matrices on which the singular value decomposition fails, `timing.lisp`
times the operations on tensors, and `states.lisp` measures the errors and the
times of those on states.

## About this library

Claude (Anthropic) wrote the pitch, survey, build plan, code and tests.
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> approved the
idea and the plans of the first two milestones, and orchestrates and maintains the project.

## License

MIT. See [LICENSE](LICENSE).
