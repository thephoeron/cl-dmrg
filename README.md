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

**Status: 0.0.1, not released.** The first of seven milestones is written:
tensors with named indices, and their QR, LQ and truncated singular value
decompositions. There are no matrix product states yet, and no DMRG.

- [CHANGELOG.md](CHANGELOG.md): what each version adds.
- [PITCH.md](PITCH.md): the approved pitch, with the design, scope,
  portability approach, assumptions and the sources checked so far.
- [BUILD-PLAN.md](BUILD-PLAN.md): the implementation plan as milestones,
  features and tasks, with the decisions still open.
- [notes/M1-PLAN.md](notes/M1-PLAN.md) and
  [notes/m1-measurements.md](notes/m1-measurements.md): the plan of the first
  milestone, and what was measured.
- [SURVEY.md](SURVEY.md): the novelty survey (metadata only) of prior art
  in Common Lisp and other languages.

## Example

cl-dmrg depends on nothing and isn't in Quicklisp. Clone it where ASDF finds it,
such as `~/quicklisp/local-projects/`, and load the system `cl-dmrg`.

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

The last digits may differ on another Lisp. Every exported symbol has a
docstring.

## Implementations

The test suite of 44 tests passes on these, on x86-64 Linux:

| Implementation | Version | Result |
| --- | --- | --- |
| SBCL | 2.6.11 | passes |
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
isn't in Quicklisp either: clone it beside cl-dmrg.

```lisp
(asdf:test-system "cl-dmrg")
```

They check results against exact integer arithmetic. The files in
[tests/tools](tests/tools) measure the tests and the library, on SBCL:
`deliberate-breaks.lisp` damages the library in 56 ways, each of which a test
must catch, `coverage.lisp` reports the branches reached, `convergence.lisp` looks
for matrices on which the singular value decomposition fails, and `timing.lisp`
times the operations.

## About this library

Claude (Anthropic) wrote the pitch, survey, build plan, code and tests.
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> approved the
idea and the first milestone's plan, and orchestrates and maintains the project.

## License

MIT. See [LICENSE](LICENSE).
