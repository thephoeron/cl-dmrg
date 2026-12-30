# CL-DMRG

A portable library, under construction, of matrix product states and operators
for quantum many-body problems in Common Lisp.

**Status: 0.0.2, not released.** Two of seven milestones are written: tensors
with named indices and their decompositions, and matrix product states with
truncation, measurements and sampling. The
[README](https://github.com/thephoeron/cl-dmrg/blob/main/README.md) has
examples and the Lisps it runs on. There are no operators for Hamiltonians
yet, and no DMRG.

## What it is meant to do

- Approximate the ground states of one-dimensional quantum systems, such as
  spin chains, Hubbard models and small molecules, with the density matrix
  renormalization group (DMRG).
- Approximate their evolution in time with time-evolving block decimation
  (TEBD).
- Build Hamiltonians as matrix product operators from sums of local terms,
  such as Pauli strings.

It is to work in floating point with controlled truncation, for systems too
large for a dense state vector. The tensor trains in
[hyperlattices](https://thephoeron.github.io/hyperlattices/) and
[open-blackfire](https://thephoeron.github.io/open-blackfire/) are exact;
this library is planned as their approximate counterpart.

## Documents

| Document | Contents |
| --- | --- |
| [Pitch](https://github.com/thephoeron/cl-dmrg/blob/main/PITCH.md) | The approved pitch: the design, scope, portability approach, assumptions and the sources checked so far. |
| [Build plan](https://github.com/thephoeron/cl-dmrg/blob/main/BUILD-PLAN.md) | The implementation plan as milestones, features and tasks, with the decisions still open. |
| [Novelty survey](https://github.com/thephoeron/cl-dmrg/blob/main/SURVEY.md) | The prior art found in Common Lisp and other languages, by a survey of names and descriptions only. |

## About this library

Claude (Anthropic) wrote the pitch, survey, build plan, code, tests and this
page. "the Phoeron" Colin J.E. Lupton approved the idea and the plans
of the first two milestones, and orchestrates and maintains the project. The license is
[MIT](https://github.com/thephoeron/cl-dmrg/blob/main/LICENSE).

---

Copyright &copy; 2026 the cl-dmrg authors: Claude (Anthropic), author, and
"the Phoeron" Colin J.E. Lupton, maintainer.

Back to [//thephoeron.github.io](https://thephoeron.github.io)
