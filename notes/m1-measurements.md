# Milestone 1 measurements

Date: 2026-12-24 · Author: Claude (Anthropic) · Orchestrator and maintainer:
"the Phoeron" Colin J.E. Lupton

[Step 0](#step-0) came before the library, and [the rest](#the-library) after
it.

## Step 0

These are the results of step 0 of [M1-PLAN.md](M1-PLAN.md): a bare one-sided
Jacobi singular value decomposition, in
[tests/tools/feasibility.lisp](../tests/tools/feasibility.lisp), run before
the library existed. They come from one Linux x86-64 virtual machine with four
cores. Times on another machine will differ.

**It passes.** Every family converges within 10 sweeps, against a limit of 12.
The largest error is 9.7 units of N · 2⁻⁵³, against a limit of 100. Nothing
signalled with underflow trapped. A real 128 × 128 matrix takes 0.08 seconds on
SBCL, against a limit of one second.

### Accuracy

Each family was tried at sizes 8, 16 and 32, real and complex, with five
matrices of each. The table shows the worst case on SBCL 2.6.11, with
underflow, overflow and invalid trapped. Errors are Frobenius norms, relative
to the matrix, in units of N · 2⁻⁵³, where N is the larger dimension.
"Values" is the largest error of a singular value, relative to the largest one,
where the values are known. "Swapping" is de Rijk's pivoting. An entry of 99
would mean no convergence in 30 sweeps.

| Family | Sweeps with QR | Without | With QR, swapping | Rebuilding | Orthogonality | Values |
| --- | --- | --- | --- | --- | --- | --- |
| random | 8 | 10 | 8 | 1.80 | 9.03 | not known |
| random, tall | 9 | 10 | 9 | 0.35 | 1.59 | not known |
| random, wide | 9 | 9 | 8 | 0.30 | 1.62 | not known |
| graded values, 1 to 1e-12 | 6 | 18 | 6 | 1.55 | 6.98 | 0.75 |
| half rank | 8 | 22 | 7 | 0.67 | 3.72 | 0.50 |
| rank 1 | 8 | 12 | 7 | 0.96 | 8.30 | 0.33 |
| all values tied | 3 | 1 | 3 | 0.82 | 2.73 | 0.50 |
| pairs tied | 8 | 15 | 6 | 1.99 | 8.23 | 1.50 |
| ties broken by 1e-15 | 7 | 8 | 6 | 1.19 | 4.11 | 0.69 |
| zero | 1 | 1 | 1 | 0.00 | 0.00 | 0.00 |
| diagonal | 1 | 1 | 1 | 0.03 | 0.32 | 0.03 |
| equal columns | 3 | 15 | 3 | 0.49 | 1.28 | 0.09 |
| ones on two diagonals | 8 | 9 | 8 | 1.58 | 6.93 | 1.02 |
| Hilbert | 7 | 16 | 6 | 0.65 | 4.76 | not known |
| columns from 1 to 1e-12 | 4 | 6 | 4 | 1.32 | 4.72 | not known |
| columns from 1 to 1e-300 | 2 | 2 | 2 | 0.65 | 1.59 | not known |
| entries near 1e300 | 8 | 10 | 7 | 2.17 | 9.02 | not known |
| entries near 1e-300 | 8 | 11 | 8 | 1.95 | 9.56 | not known |

The other Lisps agree. ABCL, Clozure CL, CMUCL and ECL ran the same sizes,
CLISP ran 8 and 16, and Clasp ran 16. Their worst errors were between 7.0 and
9.7 units, and none needed more than 10 sweeps.

### Time

Processor seconds for one decomposition of a random matrix, with the QR
factorisation first.

| Lisp | Real, 32 | Complex, 32 | Real, 64 | Complex, 64 | Real, 128 | Complex, 128 |
| --- | --- | --- | --- | --- | --- | --- |
| SBCL 2.6.11 | 0.001 | 0.004 | 0.009 | 0.026 | 0.08 | 0.23 |
| CMUCL 21f | 0.003 | 0.008 | 0.022 | 0.068 | | |
| ABCL 1.10.0, Java 25 | 0.015 | 0.039 | 0.11 | 0.42 | | |
| Clozure CL 1.14 | 0.024 | 0.052 | 0.17 | 0.56 | | |
| ECL 21.2.1 | 0.052 | 0.14 | 0.35 | 0.84 | | |
| CLISP 2.49.93+ | 0.30 | 1.0 | | | | |
| Clasp 3.0.1-432 | 0.36 | 1.3 | | | | |

The Lisps other than SBCL ran several at a time, so their figures are rough.

### What the Lisps do

| Lisp | Array asked for `double-float` | For `(complex double-float)` | 1e-200 × 1e-200 | 1e200 × 1e200 |
| --- | --- | --- | --- | --- |
| SBCL, Clozure CL, CMUCL, ECL | specialised | specialised | 0 | signals |
| Clasp | specialised | general | 0 | signals |
| CLISP | general | general | signals | signals |
| ABCL | general | general | 0 | **infinity** |

ABCL doesn't signal when a product underflows, as the plan said it did. It
signals for `exp` and `expt`. It also returns an infinity on overflow, so the
library has to check results rather than wait for an error.

### What it decides

- **QR first: kept.** For values falling from 1 to 1e-12, which is closer to
  what DMRG meets than a random matrix, it saves about two thirds of the time
  at size 128, and without it 30 sweeps are not enough there. For a random
  matrix it saves next to nothing. The plan's rule, a third of the time, is
  met by the first and not by the second.
- **Swapping columns: left out.** It saves at most two sweeps, and the
  convergence theorem behind the plan doesn't cover it.
- **Tolerance: c = 40**, four times the worst error, rounded up.
- **One fault found.** With columns falling from 1 to 1e-300, the first version
  never converged. A column just above the 2⁻⁴⁰⁰ floor loses so much to the
  floor that it can't be made orthogonal to the others. Columns with a norm
  below 2⁻³⁴⁰ now count as zero, which is far below anything rounding keeps.

## The library

### Convergence

The tests found a second fault. With LAPACK's threshold, √n · 2⁻⁵³, about one
tiny matrix in 25,000 never converged: 32 of 833,424 random ones of 2 to 12
rows, all of 2 or 3. The cosine of two columns of 2 or 3 rounded numbers can
stay at up to 2.1 · 2⁻⁵³ however often they are rotated. The threshold is now
(√n + 4) · 2⁻⁵³. [tests/tools/convergence.lisp](../tests/tools/convergence.lisp)
then found no failure in 2,065,436 matrices, and none took more than 8 sweeps.
That is evidence, not proof.

### Time

Processor seconds for the operations of one step of two-site DMRG with physical
dimension 2: `contract` joins two D × 2 × D tensors, and `qr` and `svd` take the
2D × 2D result, for a bond of dimension D. From
[tests/tools/timing.lisp](../tests/tools/timing.lisp), on the machine above.
SBCL ran alone, and the others all at once, so their figures are rough.

| Lisp | Bond D | Numbers | `contract` | `qr` | `svd` |
| --- | --- | --- | --- | --- | --- |
| SBCL 2.6.11 | 16 | real | 0.00004 | 0.0002 | 0.0015 |
| | 16 | complex | 0.00008 | 0.0005 | 0.0031 |
| | 32 | real | 0.0002 | 0.0010 | 0.010 |
| | 32 | complex | 0.0005 | 0.0028 | 0.024 |
| | 64 | real | 0.0011 | 0.006 | 0.06 |
| | 64 | complex | 0.0032 | 0.040 | 0.18 |
| CMUCL 21f | 16 | complex | 0.0003 | 0.0013 | 0.007 |
| Clozure CL 1.14 | 16 | complex | 0.0008 | 0.005 | 0.04 |
| ABCL 1.10.0 | 16 | complex | 0.0010 | 0.014 | 0.06 |
| ECL 21.2.1 | 16 | complex | 0.0023 | 0.025 | 0.16 |
| CLISP 2.49.93+ | 16 | complex | 0.034 | 0.12 | 0.94 |
| Clasp 3.0.1-432 | 16 | complex | 0.030 | 0.20 | 1.12 |

The singular value decomposition takes most of the time. DMRG makes one for
each bond in each sweep, so bonds in the hundreds will probably be slow on
SBCL and out of reach on CLISP and Clasp.

### Coverage

On SBCL the suite reaches every branch of `src/` but these, which
[tests/tools/coverage.lisp](../tests/tools/coverage.lisp) shows:

- `orthogonalize-pair` recomputes a column's norm when a rotation shortens the
  column tenfold. No matrix in the suite makes one do that.
- `recompose` checks that its result fits in a double-float. The matrix it came
  from did, so only rounding at the very end of the range could reach this.
- `proper-list-p` looks for a last cons that isn't `nil`, for a Lisp whose
  `list-length` doesn't signal an error on a dotted list. SBCL's does.
- `floored` is compiled inline everywhere, so its own body never runs.
- The structure `matrix` has default values that nothing uses.
