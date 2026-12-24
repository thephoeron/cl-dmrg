# Milestone 1 plan: tensors and decompositions

Date: 2026-12-24 · Status: **approved by Colin on 2026-12-24, with
choices 1a, 2a, 3a and 4a.** LispWorks tests wait until the end of the build
plan (M7).
Author: Claude (Anthropic) · Orchestrator and maintainer: "the Phoeron"
Colin J.E. Lupton

This plan covers F1.1 to F1.4 of [BUILD-PLAN.md](../BUILD-PLAN.md). Step 0
has been run since: [m1-measurements.md](m1-measurements.md) has its results,
and this page is corrected where they changed it. The Lisp shown is a sketch of
the interface.

Contents: [what looks wrong](#1-what-looks-wrong-in-the-approved-documents) ·
[your choices](#2-choices-that-are-yours) · [premises](#3-premises) ·
[design](#4-design) · [algorithms](#5-algorithms) · [steps](#6-steps) ·
[tests](#7-tests-and-how-each-can-fail) · [later milestones](#8-what-m1-fixes-for-later-milestones) ·
[what approval covers](#9-what-approval-covers) · [sources](#10-sources)

## 1. What looks wrong in the approved documents

1. **The storage in the pitch and F1.3 is not portable as specialised
   storage.** They ask for `double-float` and `(complex double-float)`
   arrays. The standard requires neither, and an implementation may upgrade
   either to `t`. ABCL's source upgrades both to `t`, CLISP's manual lists no
   float element type, and Clasp's source has `double-float` arrays but no
   complex ones. There, complex arithmetic goes through boxed numbers. The
   code would still be correct, but slower, and by an amount nobody has
   measured. See choice 1.
2. **One F1.4 test is too weak.** "The discarded weight equals the sum of the
   dropped squared singular values" repeats the library's own definition. It
   can catch a slip in the summing, such as adding up the kept values. It
   can't show that the weight is the error of the truncation, because it never
   looks at the matrix. The test should compare the weight with ‖A − A_r‖_F,
   computed without the library's kernels. Section 7 does that.
3. **"Random matrices of every shape" misses the hard cases.** A random dense
   matrix almost surely has full rank and distinct singular values. Rank
   deficiency, ties, zeros and bad scaling have to be constructed.
4. **The discarded weight needs a definition.** Neither document says whether
   it is relative to ‖A‖². An absolute sum of squares also leaves the range of
   double-floats when a singular value is above about 1e154. See choice 3.
5. **The survey missed one of your own libraries.** cl-photonic has a
   Householder QR (`cl-photonic/matrices:qr-decomposition`), and SURVEY.md
   doesn't mention it. This doesn't change the novelty verdict. I don't
   propose to depend on it: it takes complex matrices only, builds the full
   m × m Q, and squares column entries without scaling them first. Its
   techniques for keeping products in range are worth following.

If you approve, step 1 corrects items 1, 2 and 4 in BUILD-PLAN.md.

## 2. Choices that are yours

Each is worded so that "as recommended" settles it.

### 1. How complex entries are stored

- **1a, two `double-float` vectors, real and imaginary parts
  (recommended).** Real and complex tensors share their inner loops, and the
  storage is specialised on every Lisp here that has any float arrays, Clasp
  included. *Leaves out:* a complex array you can hand straight to
  cl-photonic or a BLAS; both need a copy, whose cost grows more slowly than
  that of the multiplication or decomposition it feeds.
- **1b, `(complex double-float)` arrays, as the pitch says.** Simplest to
  read, and LispWorks documents both the arrays and unboxed arithmetic on
  them. *Leaves out:* specialised storage on Clasp, and on ECL if its package
  was built without complex floats. Every kernel is written twice.
- **1c, one vector with the parts interleaved.** BLAS's layout, in portable
  arrays. *Leaves out:* shared kernels, as in 1b.

cl-photonic's kernels already work on separate vectors of parts, which is
why I lean to 1a. ABCL and CLISP box floats under all three.

### 2. What makes two indices the same index

- **2a, the name alone, compared with `equal` (recommended).** `contract`
  sums over the names two tensors share, and you rename an index to keep it
  apart. For ⟨ψ|ψ⟩ that means renaming the bond indices of one side.
  *Leaves out:* protection from reusing a name by accident. Unequal
  dimensions signal an error, but equal ones contract silently. `:over`
  names the indices explicitly when you want the check.
- **2b, a hidden unique identity with prime levels, as in ITensor.** Two
  indices match only when one was made from the other. *Leaves out:* names
  that can be typed and printed back; saving, reading and testing tensors all
  have to carry the identities.

Everything in M2 to M5 is written in these terms, so this is the costliest
of the four to change later.

### 3. What a discarded weight means

- **3a, relative to the whole, Σ(dropped σ²) / Σ(all σ²) (recommended).** It
  lies in [0, 1), always fits a double-float, and doesn't depend on the norm
  of the tensor. It is ITensor's default. *Leaves out:* direct comparison
  with codes that use the absolute sum when the state isn't normalised. The
  result also reports the absolute error, `discarded-norm`, for that.
- **3b, the absolute sum of squares.** What Schollwöck's review writes, for
  normalised states, and what TeNPy's cutoff bounds. *Leaves out:* a meaning
  for tensors that aren't normalised, and values beyond about 1e154.

For a normalised state the two agree.

### 4. Element access through generalized-reference

Your style guide asks for new accessors to be methods on
generalized-reference's `%ref`.

- **4a, the library's own `element`, no dependency (recommended).** A later
  optional system can add the `%ref` methods. *Leaves out:* `$` on tensors in
  M1, and it departs from the style guide.
- **4b, depend on generalized-reference.** *Leaves out:* Clasp.
  generalized-reference's README says its dependency series doesn't compile
  on the Clasp nightly. It also brings series, alexandria and closer-mop into
  a core that otherwise depends on nothing.

## 3. Premises

Yours are from the approved documents and your standing rules; the rest are
mine. "Read" means I read the source itself; "by summary" means a page
reader extracted it and I did not check it line by line.

| # | Premise | Whose | Status |
| --- | --- | --- | --- |
| 1 | Specialised `double-float` and complex arrays are available on the seven Lisps | pitch, F1.3 | **Disputed.** [CLHS 15.1.2.1](https://www.lispworks.com/documentation/HyperSpec/Body/15_aba.htm) leaves upgrading to the implementation. Read: ABCL's `getUpgradedArrayElementType` (f62e256) returns `t` for both; Clasp's `array.cc` has no complex case; ECL 21.2.1 has complex arrays only when built with `ECL_COMPLEX_FLOAT`; CCL 1.14 and SBCL have them. CLISP by summary of its manual. Step 0 shows that CMUCL and Ubuntu's ECL have both, Clasp only `double-float`, and ABCL and CLISP neither |
| 2 | LispWorks 8.1 has both kinds of array | mine | Verified: [`make-array`](https://www.lispworks.com/documentation/lw81/lw/lw-common-lisp-26.htm) lists both. Unboxed arithmetic needs the `float` optimize quality at 0 ([9.7.3 and 9.7.4](https://www.lispworks.com/documentation/lw81/lw/lw-compiler-ug-7.htm)) |
| 3 | The SVD and its truncation are the riskiest numerics | build plan | Unverified, and plausible. M4's Lanczos solver is the other candidate. Step 0 tests the SVD first |
| 4 | One-sided Jacobi is a sound method here | pitch | Verified as a method: LAPACK ships it as `xGESVJ` (read), and cites Demmel and Veselić for its accuracy. Our implementation is unverified until step 5 |
| 5 | It is fast enough in portable Lisp for M4 | mine | Supported by step 0: 0.08 s for a real 128 × 128 matrix on SBCL, and 0.23 s complex. By my count a real n × n matrix costs about 7n³ operations a sweep, so 1.5 × 10⁷ at n = 128 (bond dimension 64, spin ½). Complex costs roughly four times that. |
| 6 | Factoring by QR first makes Jacobi converge faster | mine | Supported by Drmač and Veselić, part I (by summary); used by LAPACK's `DGEJSV` (read). Step 0: about two thirds of the time for graded values, next to nothing for random matrices |
| 7 | The method converges | mine | In exact arithmetic, for fixed row- or column-cyclic order with angles in a closed interval inside (−π/2, π/2): Forsythe and Henrici, 1960 (by summary), for Hermitian matrices, which one-sided Jacobi on A handles implicitly as A*A. No proof covers rounding, skipped rotations or pivoting, so the code has a sweep limit |
| 8 | MAGICL's pure-Lisp SVD is not a base to build on | pitch | Verified that `svd-lisp` still has TODOs about complex values (read). Whether it gives wrong answers was not tested |
| 9 | Double-floats suffice for v0.1 | pitch | Unverified; reasonable, since truncation errors of interest are far above 1e-16 |
| 10 | Truncating the SVD is the best rank-r approximation in ‖·‖_F | build plan | Verified: Schollwöck, section 4.1.1, eq. 19 (by summary). With a tie at the cut it is a best one, not the only one |
| 11 | CLISP and ABCL signal floating-point underflow | mine | **Half wrong**, as step 0 found. CLISP does. ABCL 1.10.0 signals for `exp` and `expt`, but a product gives 0, and one that overflows gives an infinity |
| 12 | cl-falsify needs no additions for M1 | mine | Verified by reading its exports: seeded generators, `expect`, evidence thresholds |
| 13 | cl-isaac has no use in M1 | mine | Only tests draw numbers here, and cl-falsify's generator already replays a failure from its seed. cl-isaac comes up in M2, for random states and sampling |
| 14 | The main branch has no code and no other pull request is open | brief | Verified 2026-12-24 at de3201c |

**The known gaps in the pitch.** Only one arXiv source bears on M1:
Schollwöck, arXiv:1008.3477. Its v2 (3 January 2011) is described there as
the "final version", with the journal reference *Annals of Physics* 326, 96
(2011). I did not compare it with the published text, so whether they differ
is **not determined**. Still open, and not needed for M1: White 1992 (M4), Vidal
(M5), Crosswhite and Bacon, and Nibbi and Mendl (M3), Latorre and Picó (M4),
and Haegeman et al. (after v0.1). The feasibility script is step 0.

## 4. Design

### Packages and files

One package per layer, as in cl-photonic, and a separate package for the
generic functions, as in hyperlattices. The second is my inference about what
you want here. It lets M2's states and M3's operators add methods to `norm`,
`scale` and `inner-product` without moving a symbol later.

```
cl-dmrg.asd                 systems cl-dmrg and cl-dmrg/tests
VERSION                     0.0.1
CHANGELOG.md
src/package.lisp            every package, with its docstring
src/conditions.lisp         cl-dmrg/conditions
src/generic-interface.lisp  cl-dmrg/generic-interface
src/arithmetic.lisp         cl-dmrg/arithmetic (internal: scaling, floors, kernels)
src/tensors.lisp            cl-dmrg/tensors
src/orthogonal.lisp         cl-dmrg/decompositions: QR and LQ
src/singular-values.lisp    cl-dmrg/decompositions: SVD and truncation
src/cl-dmrg.lisp            cl-dmrg, which exports what the public layers export
tests/                      one file per layer, plus package, suite and reference
tests/tools/                feasibility, coverage, deliberate-breaks, timing
.github/ci/, .github/workflows/ci.yml
```

`cl-dmrg` depends on nothing; `cl-dmrg/tests` depends on cl-falsify. Claude
is `:author`, Colin is `:maintainer`, and the licence is MIT.

### Classes

All are `standard-class` instances with no metaobject tricks and no custom
definers, so nothing here should stand in the way of BAPHOMET.

```
index                          a name (compared by equal) and a dimension >= 1
tensor                         abstract: an ordered list of indices, names distinct
  dense-tensor                 abstract: every entry stored, last index fastest
    real-tensor                one vector of double-floats
    complex-tensor             two vectors of double-floats (choice 1a)
decomposition                  abstract: left-factor and right-factor
  orthogonal-triangular        from qr
  triangular-orthogonal        from lq
  singular-value-decomposition singular values and the truncation report
```

- Operations dispatch on both arguments, so real with real stays real and
  anything with a complex tensor becomes complex.
- Every operation returns fresh storage. No two tensors share a vector, so
  `(setf element)` on one never changes another.
- A tensor with no indices is allowed and holds one number.

### Exported names

| Package | Names |
| --- | --- |
| `cl-dmrg/conditions` | `dmrg-condition`, `dmrg-condition-operator`, `dmrg-error`, `argument-error` and its readers `-name`, `-value`, `-expected`; `index-mismatch` with `-index`, `-expected`, `-actual`; `out-of-range` with `-value`; `no-convergence` with `-sweeps`, `-cosine`; the restart `accept-factors` |
| `cl-dmrg/generic-interface` | `indices`, `rank`, `size`, `element` and `(setf element)`, `norm`, `inner-product`, `scale`, `add`, `conjugate-entries`, `contract`, `permute-indices`, `rename-indices`, `merge-indices`, `split-index`, `qr`, `lq`, `svd`, `truncate-decomposition`, `recompose`, `left-factor`, `right-factor`, `singular-values`, `discarded-weight`, `discarded-norm` |
| `cl-dmrg/tensors` | `index`, `make-index`, `index-p`, `index-name`, `index-dimension`; `tensor`, `dense-tensor`, `real-tensor`, `complex-tensor`, `tensor-p`, `make-tensor` |
| `cl-dmrg/decompositions` | `decomposition`, `orthogonal-triangular`, `triangular-orthogonal`, `singular-value-decomposition`, `svd-sweeps`, `svd-split-tie-p` |

`rename-indices`, `conjugate-entries`, `norm`, `inner-product`, `scale` and
`add` go beyond F1.3's list. Overlaps in M2 need them, and so do M1's own
checks of a factorisation.

### How it would read

```lisp
(let* ((theta (make-tensor '((left 8) (up 2) (down 2) (right 8))
                           :initial-contents entries))
       (factors (svd theta '(left up)
                     :bond 'middle
                     :maximum-bond 10
                     :maximum-discarded-weight 1d-10)))
  (values (left-factor factors)         ; indices left, up, middle
          (singular-values factors)     ; a vector, largest first
          (right-factor factors)        ; indices middle, down, right
          (discarded-weight factors)))
```

### Conditions

| Condition | Signalled when |
| --- | --- |
| `argument-error` | an argument has the wrong type or value: a dimension below 1, a repeated index name, a bond limit below 1, a weight limit outside [0, 1), an unknown index, or a size at or above `array-total-size-limit` |
| `index-mismatch` | two indices to be contracted or added have the same name and different dimensions, or a split doesn't multiply out |
| `out-of-range` | an entry given is NaN, infinite or too large for a double-float, or a result would be |
| `no-convergence` | the sweep limit is reached. The restart `accept-factors` returns the factors as they stand: LAPACK documents that they still rebuild the matrix, but U may not be orthonormal to tolerance |

Each names the exported operator that signalled it. Warnings wait until
something needs one.

## 5. Algorithms

### One rule for range

CLISP signals an error where a product underflows, and the other Lisps return
zero. So every kernel, contraction included, works like this:

1. Multiply the input by a power of two, which is exact, so that its largest
   part lies in [½, 1).
2. Set parts below 2⁻⁴⁰⁰ (about 1e-120) to zero, on input and after each
   rotation or reflection.
3. Multiply the result back, and signal `out-of-range` if it doesn't fit.

A column of the Jacobi iteration whose norm falls below 2⁻³⁴⁰ counts as zero as
a whole. Step 0 found that the iteration otherwise never ends: the floor takes
too much of so short a column to leave it orthogonal to the others.

A product of two parts is then zero or at least 2⁻⁸⁰⁰, and a sum of such
products zero or at least 2⁻⁸⁵², both well inside the normal range. The cost
is that entries more than 120 orders of magnitude below the largest count as
zero. I derived these bounds by hand; step 0 ran without a signal with traps on.

Two details are easy to get wrong. Coefficients that multiply a whole column
need the same floor, or their products can still underflow. The tangent of a
Jacobi angle must *not* be floored: it can be as small as about 2⁻⁴⁷⁴, and
setting it to zero would leave that pair of columns unrotated for ever.

### Contraction

Copy both tensors into matrix order, free indices against shared ones, then
multiply with a cache-friendly loop order. The result's indices are the first
tensor's free indices, then the second's. With no shared index it is the
outer product. A free index name that would appear twice is an error.

### QR and LQ

Householder reflections, thin form: Q is m × k and R is k × n, with
k = min(m, n). R's diagonal is made real and non-negative, which makes the
factors unique when the matrix has full rank, so Lisps can be compared with
one another. A rank-deficient matrix still gives an orthonormal Q; R then
has zeros on its diagonal, up to rounding. LQ is the QR of the adjoint.
Neither ever truncates.

### Singular values

1. If the matrix is wider than tall, work on its adjoint.
2. Factor AP = QR with column pivoting. Tall matrices shrink to n × n here.
3. Run one-sided Jacobi on the columns of R*, in row-cyclic order, with the
   smaller rotation angle, so |θ| ≤ π/4. For complex columns a phase makes
   their inner product real first.
4. Rotate a pair p, q only while |⟨p, q⟩| > (√n + 4) · 2⁻⁵³ · ‖p‖ ‖q‖, with n
   the length of the columns. LAPACK's default threshold is √n · 2⁻⁵³, but with
   it about one tiny matrix in 25,000 never converged ([measurements](m1-measurements.md)). Stop after a sweep with
   no rotation. The limit is 30 sweeps, also LAPACK's.
5. The column norms are the singular values. With W the product of the
   rotations, U is QW, orthonormal whatever the rank. V comes from the
   normalised columns, and a zero column is replaced by a unit vector
   orthogonal to the rest.
6. Sort, largest first.

- **Order of pairs.** LAPACK swaps columns by norm as it goes (de Rijk's
  pivoting). I propose the fixed cyclic order instead, because that is what
  the convergence theorem in premise 7 covers. Step 0 shows whether it costs
  sweeps.
- **Not promised:** the phases of the singular vectors, the basis within a
  group of equal singular values, or small singular values to high *relative*
  accuracy. Errors are bounded relative to the largest one, which is what
  truncation needs.
- **Not chosen:** eigenvalues of A*A, which lose singular values below about
  1e-8 of the largest; and Golub–Kahan bidiagonalisation, usually faster but
  longer to write and test. It is the fallback if step 0 fails.

### Truncation

Given σ₁ ≥ … ≥ σ_k ≥ 0, a bond limit χ and a weight limit ω:

1. Take the smallest r ≥ 1 whose dropped weight is at most ω, summing from the
   smallest value up.
2. Reduce r to χ if it is larger. The bond limit always wins, so the reported
   weight can exceed ω.
3. If `:tie-tolerance` τ is given, lower r until σ_r exceeds σ_{r+1} by more
   than the fraction τ.

| Case | What happens |
| --- | --- |
| No limits given | Nothing is dropped, not even exact zeros |
| ω = 0 | Exact zeros are dropped, except that one value always stays |
| Everything could be dropped | One value is kept. A bond has dimension at least 1 |
| Zero matrix | One singular value of 0 if a limit is given; weight 0 by definition; factors still orthonormal |
| Tie at the cut, no τ | The cut goes through the tie, and `svd-split-tie-p` says so |
| Tie at the cut, with τ | The whole group is dropped, so the weight can exceed ω |
| Every kept value tied | The tie can't be avoided: r stays, and `svd-split-tie-p` is true |
| Cut among zeros | Not a tie, since nothing is lost |

Two values count as tied when they differ by at most the fraction τ, or 1e-10
when τ isn't given. That can miss a true tie between values below about 1e-6 of
the largest, which rounding alone can separate by more.

Cutting through a tie can break a symmetry of the state, which is why TeNPy
offers the same option. Like TeNPy's, it is off by default. The kept values
are not rescaled; whether to normalise is M2's business.
`truncate-decomposition` cuts an existing decomposition without factoring
again.

## 6. Steps

Each step ends with a pushed commit on this pull request.

**Step 0. Feasibility.** One script, `tests/tools/feasibility.lisp`, holds a
bare real and complex Jacobi SVD, with and without the QR in front. Its
results go in `notes/m1-measurements.md`.
- On each Lisp: the upgraded array types, and whether underflow signals.
- On n = 8 to 32 on every Lisp, and up to 128 on SBCL: sweeps, time, and the
  errors in rebuilding, orthogonality and known singular values.
- It passes if every family in section 7 converges within 12 sweeps, errors
  stay below 100 · n · 2⁻⁵³ · ‖A‖_F, nothing signals with underflow trapped,
  and a real 128 × 128 matrix takes under a second on SBCL. These limits are
  my judgment, not measurements.
- The QR in front stays only if it saves a third of the time at n = 128.
  Without it, U rather than V needs its zero columns replaced.
- **If it fails, I stop and bring you the numbers** before writing library
  code.

**Step 1. F1.1.** The system, packages, conditions and generic functions,
version 0.0.1, `CHANGELOG.md`, and the corrections to BUILD-PLAN.md.

**Step 2. F1.2.** The `cl-dmrg/tests` system, the runner, and the coverage
and deliberate-break scripts.
- CI follows cl-photonic: Ubuntu 24.04, seven Lisps from their most recent
  binary releases, SBCL alone required. It runs only when `*.lisp`, `*.asd`
  or the CI files change, or by hand.
- The runner exits non-zero on failure and prints a pass line that CI also
  looks for, because ECL can exit 0 after an internal error.
- No LispWorks run is asked for here. That check is in M7 of BUILD-PLAN.md,
  and the README says that LispWorks hasn't been run yet.

**Step 3. F1.3.** Indices, tensors, `contract` and the reshaping operations.

**Step 4. F1.4, first half.** QR and LQ. They come before the SVD, which uses
them.

**Step 5. F1.4, second half.** The SVD, without truncation.

**Step 6. Truncation**, and `truncate-decomposition`.

**Step 7. Close.** Branch coverage on SBCL, with each unreached branch listed
and explained; every deliberate break caught; timings; the README's table of
implementations; and the status lines in the README and on the site. Then the
pull request is marked ready for your review. You merge and tag.

## 7. Tests, and how each can fail

Three rules hold throughout.

- **Independent references.** A double-float is a whole number of units of
  2⁻¹⁰⁷⁴, so the reference computes products and residuals exactly, in integers,
  by the definition, one entry at a time. Rationals would do the same, but SBCL
  2.6.11 can exhaust its heap while it reduces large fractions. It shares no
  code with the kernels. It is slow, so property tests stay at 9 × 9 or less,
  and single cases go up to 30 × 30 and 200 × 2.
- **Tolerances** have the form c · max(m, n) · 2⁻⁵³ · ‖A‖_F. Step 0 sets c at
  four times the worst error seen, and records it. A break that adds an error
  of 100 times the tolerance must be caught.
- **Every test has a break.** `tests/tools/deliberate-breaks.lisp` damages the
  library in one place, and the tests aimed there must fail.

| Test | Reference | A break it must catch |
| --- | --- | --- |
| Conditions carry their slots, and name the operator | stated values | a reader returns the wrong slot |
| Every exported symbol has a docstring and a test | the package itself | a stray export; a missing docstring |
| Entries given are entries read, for every rank from 0 to 4 | the input | strides computed first index fastest |
| `contract` on random shapes, 0 to 3 shared indices, mixed real and complex | exact sum over all indices | the imaginary product's sign; free indices in the wrong order |
| `inner-product` conjugates its first argument | exact sum | the conjugation is left out |
| Merge then split, and permute then its inverse, give the same bits | the input | the merge order is reversed |
| Mismatched dimensions, repeated names and unknown names signal | the condition and its slots | the check is removed |
| QR and LQ rebuild A; Q orthonormal; R exactly zero below its diagonal, real and non-negative on it | exact residual | the reflection's sign; a reflection skipped |
| SVD rebuilds A; both factors orthonormal; values sorted | exact residual | one rotation applied to only one factor; the sort removed |
| Known singular values: UΣV* built from chosen Σ; the n × n bidiagonal matrix of ones, whose values are 2 cos(kπ/(2n+1)) | closed form | a looser stopping threshold; a value scaled by 1 + 1e-10 |
| The reported weight and norm equal the error of the rebuilt, truncated matrix | ‖A − A_r‖_F, computed exactly | the weight summed over the kept values; not divided by the total |
| The truncated rank for stated spectra and limits | worked by hand | `<` for `<=` at a limit; the tie rule ignored |
| A given number of sweeps that is too few signals, and `accept-factors` returns factors that rebuild A | exact residual | the limit is ignored |

The weight test compares ‖A − A_r‖_F with the reported norm, not the squares.
For a very small weight the squares would sit below rounding error, and the
test would pass on nothing.

**Matrix families** for the decompositions, each real and complex: 1 × 1,
1 × n, n × 1, square, 2 × 200 and 200 × 2; zero; rank 1; every rank below
full; repeated columns; a zero row or column; diagonal; already orthonormal,
where all values tie; pairs of tied values; ties broken by 1e-15; columns
scaled from 1 to 1e-12; entries near 1e300, 1e-300 and both at once; and a
Hilbert matrix, which is nearly singular.

**NaN and infinity** must signal `out-of-range` from `make-tensor` and
`(setf element)`, so no later operation sees one. A Lisp that can't make such
a value skips the test and says so. A contraction whose result overflows must
signal on every Lisp, whether or not it traps overflow.

**Traps.** On SBCL the numerical tests also run with underflow, overflow and
invalid trapped, to imitate CLISP. No test reads a text file, so
line endings don't matter.

## 8. What M1 fixes for later milestones

- **M2** takes index names (choice 2), QR for moving the centre, and leaves
  normalising to itself. The discarded weight equals the state's own error
  only when the tensor cut is the orthogonality centre. M1 can't check that,
  and M2 must.
- **M4 and M5** take the truncation rules and report as they stand.
- **D1, D2 and D3 stay open.** Nothing here constrains them. A truncated
  circuit mode would use the same truncation. A hyperlattices bridge can
  build tensors from rationals, since `make-tensor` takes any real or complex
  numbers. Excited states need `inner-product` and `add`, which are here.
- **Conserved quantities in v0.2** need indices with charges and block-sparse
  storage. `index` and `tensor` can be subclassed for that, and operations
  are generic, but I haven't designed it, so some rework is possible.

## 9. What approval covers

- Building steps 0 to 7 on this pull request.
- Installing, in Claude's workspace only: the latest SBCL binary from
  sbcl.org's downloads; the binary releases of the other six Lisps that your
  CI already uses, and Java 25 for ABCL; Quicklisp; and cl-falsify from your
  GitHub.
- Choices 1 to 4 as recommended, unless you say otherwise.

It does not cover merging, tagging, or any later milestone.

## 10. Sources

- LAPACK, `SRC/dgesvj.f` and `SRC/dgejsv.f`, master branch, read 2026-12-24:
  <https://github.com/Reference-LAPACK/lapack>. Read for the threshold, the
  sweep limit and the behaviour without convergence. No code is taken from it.
- Z. Drmač and K. Veselić, "New fast and accurate Jacobi SVD algorithm",
  parts I and II, 2008; also LAPACK Working Notes 169 and 170. Part I by
  summary, part II not read.
- J. Demmel and K. Veselić, "Jacobi's method is more accurate than QR", *SIAM
  J. Matrix Anal. Appl.* 13, 1204 (1992). By summary; its formulas came
  through garbled, so nothing here quotes a bound from it.
- G. E. Forsythe and P. Henrici, "The cyclic Jacobi method for computing the
  principal values of a complex matrix", *Trans. Amer. Math. Soc.* 94, 1
  (1960). By summary.
- P. P. M. de Rijk, *SIAM J. Sci. Stat. Comput.* (1989),
  doi:10.1137/0910023. Not read; cited by LAPACK for the pivoting.
- U. Schollwöck, arXiv:1008.3477v2, sections 2.2, 4.1.1 and 4.1.2. By summary;
  versions discussed in section 3.
- ITensors.jl, `NDTensors/src/truncate.jl` and `default_kwargs.jl`, read; its
  [page on index identity](https://itensor.github.io/ITensors.jl/dev/Einsum.html),
  by summary. TeNPy, `tenpy/linalg/truncation.py`, read.
- ABCL `Lisp.java`, Clasp `src/core/array.cc`, ECL 21.2.1 `src/c/array.d`, CCL
  1.14 `level-0/l0-array.lisp`, SBCL `vm-array.lisp`, and MAGICL
  `svd.lisp`: read in the parts cited.
- The maintainer's cl-photonic 0.6.0, hyperlattices 2.3.0, cl-falsify 0.1.2
  and generalized-reference 1.2.0: read in the parts cited.
