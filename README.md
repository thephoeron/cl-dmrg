# cl-dmrg

A planned portable library of matrix product states and operators for
quantum many-body problems in Common Lisp. It approximates the ground
states of one-dimensional systems (spin chains, Hubbard models, small
molecules) with the density matrix renormalization group (DMRG), and their
time evolution with time-evolving block decimation (TEBD), in floating
point with controlled truncation. It builds Hamiltonians as matrix product
operators from sums of local terms, such as Pauli strings. It is meant for
systems beyond the reach of a dense state vector, and as the approximate
counterpart of the exact tensor trains in
[hyperlattices](https://github.com/thephoeron/hyperlattices) and
[open-blackfire](https://github.com/thephoeron/open-blackfire).

**Status: pitch only. No code yet.** The pitch is the starting point for
building the library later with Claude Code.

- [PITCH.md](PITCH.md): the approved pitch, with the design, scope,
  portability approach, assumptions and the sources checked so far.
- [BUILD-PLAN.md](BUILD-PLAN.md): the implementation plan as milestones,
  features and tasks, with the decisions still open.
- [SURVEY.md](SURVEY.md): the novelty survey (metadata only) of prior art
  in Common Lisp and other languages.

## About this library

The pitch, survey and build plan were written by Claude (Anthropic).
"the Phoeron" Colin J.E. Lupton <thephoeron@protonmail.com> approved the
idea, and orchestrates and maintains the project.

## License

MIT. See [LICENSE](LICENSE).
