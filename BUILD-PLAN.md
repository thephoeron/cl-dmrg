# cl-dmrg build plan

This is the implementation plan from [PITCH.md](PITCH.md), laid out as a
hierarchy three levels deep:

1. **Milestones** (`M1`, `M2`, ...): each becomes a GitHub milestone.
2. **Features** (`F1.1`, `F1.2`, ...): each becomes an issue in its milestone.
3. **Tasks** (the bullets under a feature): each becomes a sub-issue of
   that feature's issue. A feature with only one task stays a single issue,
   with no sub-issue.

Each milestone starts only after Colin approves it, as the pitch says. The
novelty survey is done; see [SURVEY.md](SURVEY.md). This plan covers v0.1;
the pitch's "Roadmap after v0.1" lists what comes later.

Every feature's tests use cl-falsify and follow the same evidence standard as
Colin's other public libraries: every exported symbol tested, branch coverage
measured on SBCL with sb-cover, and each test shown able to fail.
Floating-point results are compared by tolerance, never by equality.

## Open decisions

These are Colin's to make. None of them is decided by this plan, and the
approval of the pitch didn't answer them. The first two are the pitch's own
questions.

- **D1, a truncated circuit mode** (before M5): whether v0.1 also runs
  gate-model circuits approximately, beside open-blackfire's exact register,
  or leaves circuits to open-blackfire entirely. This plan has no feature
  for it; a yes would add one after M5.
- **D2, where the hyperlattices bridge lives** (before M6): here, or in
  hyperlattices as an optional system. F6.1 is written as if it lived here,
  and moves if the answer is hyperlattices.
- **D3, excited states** (before M4): the pitch lists them both under v0.1's
  DMRG and under v0.2 in its roadmap. This plan follows the pitch's
  implementation steps, which leave them out of v0.1.

## M1. Tensors and decompositions

The riskiest numerics in the plan are the singular value decomposition and
its truncation (F1.4), so they come before anything that relies on them.

### F1.1 System, packages and conditions

- Add `cl-dmrg.asd` with the `cl-dmrg` system, Claude as `:author`, Colin as
  `:maintainer`, the MIT licence and a SemVer version.
- Define the packages and the library's condition hierarchy.

### F1.2 Test harness and continuous integration

- Set up the `cl-dmrg/tests` system on cl-falsify, a test runner that exits
  non-zero on failure, and the sb-cover branch-coverage script.
- Add a GitHub Actions workflow on Linux for the seven Lisps Colin's other
  libraries use (SBCL, CCL, ECL, ABCL, Clasp, CLISP, CMUCL), with only SBCL
  required to pass and every result visible.
- List each implementation, version and result in the README.

### F1.3 Labelled dense tensors

- Represent a tensor with a name and a dimension for each index, stored in a
  double-float array, or in two for a complex tensor: the real parts and the
  imaginary parts. Several Lisps have no compact array of complex numbers.
- Contract two tensors by their shared labels.
- Permute indices, and merge and split them by reshaping.

### F1.4 Decompositions

- One-sided Jacobi singular value decomposition for real and complex
  matrices.
- Truncation by bond dimension, by discarded weight, or both, with the
  discarded weight reported. The weight is relative: the sum of the dropped
  squared singular values over the sum of them all.
- Householder QR and LQ.
- Test on random real and complex matrices of every shape: the factors
  rebuild the matrix, U and V have orthonormal columns, and the reported error
  equals the norm of the difference between the matrix and its truncation.

## M2. Matrix product states

### F2.1 Construction

- Product states, and random states made of independent, uniformly random
  orthonormal tensors.
- Conversion from a dense vector by successive decompositions, and back for
  small sizes. By default, singular values at the level of rounding are
  dropped, without which no state gets the bond dimension it needs.
- Test the dense round trip for up to 12 sites.

### F2.2 Canonical forms

- Left, right and mixed canonical forms, with the orthogonality centre
  tracked.
- Moving the centre, with and without truncation.
- Test that the share of the squared norm reported as lost is the true one, for
  truncation at every cut in turn.

### F2.3 Measurements on a state

- Overlaps and norms.
- Expectation values of local operators, and correlation functions.
- Entanglement entropy at each cut.
- Test the GHZ state: bond dimension 2, and entropy ln 2 at every cut. Test the
  W state too, whose Schmidt values change from cut to cut.

### F2.4 Sampling

- Draw measurement outcomes from a state, with the random source as an
  argument.
- Test each outcome against the exact probabilities, given the random numbers
  that led to it.
- Test sampling frequencies against exact probabilities by binomial tails,
  corrected for testing many outcomes at once, with the seeds recorded.

## M3. Matrix product operators

### F3.1 Builder from local terms

- Take a Hamiltonian as a sum of local terms, for example Pauli strings with
  coefficients, nearest-neighbour or long-range.
- Build the operator with the finite-state-automaton construction
  (Crosswhite and Bacon, arXiv:0708.1221).
- Take fermion operators through the Jordan–Wigner mapping.

### F3.2 Compression and arithmetic

- Compress by singular value decomposition.
- Sums and products of operators.
- Expectation value of an operator in a matrix product state.
- Test that the dense matrix of the operator equals the dense Hamiltonian
  for up to 10 sites.
- Test the bond dimensions of the standard models: 3 for the
  transverse-field Ising chain (arXiv:2312.08861, eq. 28) and 5 for the
  Heisenberg chain (arXiv:1008.3477, eq. 184).

## M4. DMRG

### F4.1 Local eigensolver

- A Lanczos solver for the lowest eigenpair of the local problem, applied
  through the environment tensors without forming the matrix.

### F4.2 Two-site sweeps

- Two-site DMRG with truncation at each step, and the energy and discarded
  weight reported for each sweep.
- Stopping rules by energy change, number of sweeps or both.

### F4.3 Single-site sweeps and variance

- Single-site DMRG at fixed bond dimension.
- Energy variance of a state.

### F4.4 Physics checks

- Ground energies against exact diagonalization for up to 14 sites.
- The open transverse-field Ising chain against its free-fermion solution.
- The Heisenberg chain's energy per site, extrapolated in the chain length,
  against the Bethe-ansatz value 1/4 − ln 2 for the infinite chain (quoted
  in arXiv:0812.1761).
- The energy variance falls as the bond dimension grows.

## M5. TEBD

### F5.1 Time evolution

- Two-site gates from a nearest-neighbour Hamiltonian.
- Second-order and fourth-order Trotter splits, in real and imaginary time.
- Truncation at each step, with the norm and energy drift reported.

### F5.2 Time-evolution checks

- Test against exact evolution of a dense vector for up to 12 sites.
- Test that the Trotter error scales with the step as each order predicts.

## M6. Bridges

### F6.1 hyperlattices (D2)

- Convert an exact `tensor-train` to a floating-point matrix product state.
- Convert back for small cases, rounding to a stated tolerance.
- Test that exact and floating-point trains agree to tolerance on random
  small states.

### F6.2 cl-fermion

- Take cl-fermion's Pauli sums or fermionic operators as input to the
  operator builder. This waits until cl-fermion has code; if it still has
  none when M6 starts, the feature moves past v0.1.

## M7. Documentation and first release

### F7.1 Documentation

- README with worked examples (a ground state and a quench) and an "About
  this library" section crediting Claude as author and Colin as orchestrator
  and maintainer.
- API reference for every exported symbol.
- CHANGELOG.

### F7.2 Release readiness

- Confirm full branch coverage, or list each branch not reached with the
  reason.
- Run the whole suite in LispWorks 8.1 on Windows, which CI doesn't cover:
  `lw81.exe -init - -siteinit - -build .github/ci/run-tests.lisp`, from the
  repository root. Colin runs it. Fix what it finds, and record the result in
  the README.
- Set the release version to 0.1.0 by SemVer. Colin makes the tag.

## After v0.1

- Move the linear algebra under the tensors (F1.3) and the decompositions (F1.4)
  to the native linear algebra planned for
  [EigenLisp's standard libraries](https://github.com/EigenLisp/design-specification/blob/main/plan/phases/4-libraries.md),
  once they have it. It has no date, and no milestone above waits for it.
