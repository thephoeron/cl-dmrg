# CL-DMRG

A planned portable library of matrix product states and operators for
quantum many-body problems in Common Lisp.

**Status: pitch only. There is no code yet**, so there is nothing to install
and no API to document. The pitch is approved, and the library will be built
from the build plan, one milestone at a time.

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

The pitch, survey, build plan and this page were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton approved the idea, and orchestrates and
maintains the project. The license is
[MIT](https://github.com/thephoeron/cl-dmrg/blob/main/LICENSE).

---

Copyright &copy; 2026 the cl-dmrg authors: Claude (Anthropic), author, and
"the Phoeron" Colin J.E. Lupton, maintainer.

Back to [//thephoeron.github.io](https://thephoeron.github.io)
