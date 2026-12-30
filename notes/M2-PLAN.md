# Milestone 2 plan: matrix product states

Date: 2026-12-30 · Status: **approved by Colin on 2026-12-30, with choices 1a,
2a, 3a and 4a.** Built the same day:
[m2-measurements.md](m2-measurements.md) has what was measured and what differs
from this plan.
Author: Claude (Anthropic) · Orchestrator and maintainer: "the Phoeron"
Colin J.E. Lupton

This plan covers F2.1 to F2.4 of [BUILD-PLAN.md](../BUILD-PLAN.md), on top of
milestone 1's tensors. The Lisp shown is a sketch of the interface. Numbers
marked *trial* come from a throwaway script that ran the ideas below on
milestone 1's code. The script isn't in the repository, and its results have to
be measured again on the real code.

Contents: [what looks wrong](#1-what-looks-wrong-in-the-approved-documents) ·
[your choices](#2-choices-that-are-yours) · [premises](#3-premises) ·
[design](#4-design) · [algorithms](#5-algorithms) ·
[limits](#6-numerical-limits) · [tests](#7-tests-and-how-each-can-fail) ·
[steps](#8-steps) · [later milestones](#9-what-this-fixes-for-later-milestones) ·
[what approval covers](#10-what-approval-covers) · [sources](#11-sources)

## 1. What looks wrong in the approved documents

1. **The GHZ test in F2.3 fails as written, if the state comes from a dense
   vector.** It asks for bond dimension 2. Milestone 1's `svd` drops nothing
   unless it is given a limit, not even exact zeros, so a 10-site GHZ vector
   gives bonds of up to 32 (trial). A limit of 0 is enough for GHZ, but not for
   states whose zeros are rounded: the W state then keeps up to 6 where 2 are
   needed, and a random state of bond dimension 3 keeps 32. So conversion from
   a dense vector needs a small limit by default. Section 5 proposes 1e-28.
2. **GHZ alone is a weak test of entropy.** Its two Schmidt values are equal at
   every cut, so code that mixes up two cuts, or the order of the values,
   passes. The W state has a closed form that changes from cut to cut:
   √(k/N) and √(1 − k/N).
3. **F2.4's frequency test is weaker than it needs to be.** A sampler is an
   ordinary function from random numbers to outcomes. Given the numbers, each
   outcome can be checked against the exact probabilities, with no statistics
   and no false alarms. I propose that as the main test, and keep the binomial
   tails as a second one, corrected for testing many outcomes at once.
4. **F2.1 doesn't say what a random state is.** Several distributions go by
   that name. Section 5 defines one.
5. **Neither document says who normalises.** Milestone 1 left that to this one.
   See choice 2.
6. **Three statements are out of date.** The README, `cl-dmrg.asd` and the CI
   workflow say that cl-falsify isn't in Quicklisp. It is, since the dist of
   2026-12-26. And SBCL 2.7.0 came out on 2026-12-29, while CI uses 2.6.11.

If you approve, step 1 corrects items 1 to 4 in BUILD-PLAN.md, and item 6.

## 2. Choices that are yours

Each is worded so that "as recommended" settles it.

### 1. What the indices of a state are called

Milestone 1 contracts by name alone, so these names decide what `contract`
does to the tensors of a state. This is the costliest of the four to change
later.

- **1a, a name for each place (recommended).** Sites are numbered from 0. The
  tensor at site k has the indices `(:bond k)`, `(:site k)` and `(:bond k+1)`.
  Contracting two neighbours sums over the bond between them and nothing else.
  Cut k is bond k, and has k sites to its left. Numbering from 0 agrees with
  `element`'s subscripts and with TeNPy. *Leaves out:* the physicist's habit
  of numbering from 1, which ITensor follows. The bra's bonds have to be
  renamed in an overlap.
- **1b, the same three names on every tensor**, such as `:left`, `:site` and
  `:right`. Shorter to type. *Leaves out:* safety. `contract` on two neighbours
  would sum over all three shared names without an error when the dimensions
  agree, so every use needs a renaming first.

### 2. Where the norm of a state lives

- **2a, in the state, with nothing rescaled unless you ask (recommended).** A
  state is any vector, zero included. Its norm sits in the tensor at the
  orthogonality centre. Truncation shrinks the norm by exactly what it drops,
  and `normalize` or `:normalize t` sets it back to 1. Means, entropies and
  samples are always those of the normalised state. ITensor's truncation works
  this way. *Leaves out:* a guarantee that a state you are handed has norm 1.
  M4 and M5 will ask for normalisation in their sweeps.
- **2b, always normalised, with the norm kept beside it as a number.** TeNPy's
  way. *Leaves out:* the plain meaning of `scale` and `inner-product`, which
  then need the extra factor, and one place to look: every operation has two
  things to keep right.

### 3. Where random numbers come from

- **3a, your cl-isaac, behind an ordinary function (recommended).**
  `(make-random-source seed)` gives a source that yields the same numbers on
  every Lisp, seeded as cl-oqs seeds its own. Whatever takes a source also takes
  any function of no arguments that returns a double-float from 0 up to but not
  1. *Leaves out:* a core with no dependencies, which the README now
  advertises. cl-isaac itself depends on nothing, is in Quicklisp, and by its
  README passes on the same seven Lisps.
- **3b, the function alone.** The core keeps no dependencies. *Leaves out:* a
  repeatable default. Every user brings a generator, and the tests need
  cl-isaac anyway.
- **3c, `cl:random` with a random state.** *Leaves out:* results that can be
  repeated on another Lisp, since each has its own generator.

### 4. The optional BLAS/LAPACK back end and MAGICL bridge

The pitch keeps both open: a back end through CFFI on the roadmap after v0.1,
and a bridge as a possibility under portability. Your later decision is that
matrix code is written here for now, in portable Lisp, and moves to EigenLisp's
standard libraries.

- **4a, take both off (recommended).** Then there is one plan for faster linear
  algebra. A foreign back end would need its own storage copies, tests and
  platform support, and the move to EigenLisp would retire it. *Leaves out:*
  the quickest known way to large bonds. Milestone 1 expects bonds in the
  hundreds to be slow, and EigenLisp's libraries have no date.
- **4b, keep both as they are.** Neither blocks a milestone. *Leaves out:* a
  roadmap that matches your decision.
- **4c, keep the BLAS/LAPACK line only, until EigenLisp is ready.**
  *Leaves out:* the bridge, which adds little: MAGICL's fast paths are BLAS and
  LAPACK too, and its Lisp SVD has open TODOs on complex entries.

With 4a chosen, step 1 took both out of the pitch.

## 3. Premises

Yours are from the approved documents and your rules; the rest are mine.
"Read" means that I read the source itself.

| # | Premise | Whose | Status |
| --- | --- | --- | --- |
| 1 | Milestone 1's code is a sound base | brief | Verified in part: its 44 tests pass on SBCL 2.7.0 here, and CI was green on seven Lisps at the merge. LispWorks hasn't been run, as you decided |
| 2 | GHZ has bond dimension 2 and entropy ln 2 at every cut | F2.3 | Verified for the state itself, with natural logarithms (trial: exact to the last digit). **Disputed** for a conversion without a limit: see section 1 |
| 3 | A dense round trip at 12 sites is a practical test on every Lisp | F2.1 | Supported. Trial, one random complex vector: 0.03 s on SBCL and 8 s on CLISP. The other five weren't timed. Clasp was the slowest in milestone 1, so it is the one to watch |
| 4 | The state needs an orthogonality centre, tracked | F2.2 | Verified: milestone 1's discarded weight is the state's own error only there. Trial, one cut: away from the centre it reported 0.500 where the true loss was 0.472, and at the centre 0.311 for 0.311 |
| 5 | Truncating every cut in one sweep loses exactly 1 − Π(1 − wₖ) of the squared norm | mine | Derived in section 5, and agreed to 2e-15 in 6 trials. Schollwöck's eq. 58 (read) gives only an upper bound, with a factor of 2, from the original state's own tails. It cites Verstraete and Cirac, whose Lemma 1 (read) it is |
| 6 | One sample costs about Nχ²d operations | mine | Verified: Ferris and Vidal (read) give χ² with the centre in place. Trial: 0.01 s for 100 sites at bond 64 on SBCL |
| 7 | Independent random isometries make a sensible random state | mine | A judgment. Garnerone and others (read) study states built from Haar-random unitaries, mostly with the same one at every site. Mine differ from site to site. It isn't the uniform distribution over all states of the chain |
| 8 | QR of a Gaussian matrix gives a uniformly random isometry | mine | Verified by argument: the factors are unique when R's diagonal is positive, as milestone 1 makes it, and multiplying a Gaussian matrix by a unitary doesn't change its distribution. Mezzadri's paper is the usual reference; I read its abstract only |
| 9 | Doubles suffice for the norm of any state | mine | **False for overlaps of long chains.** Two random product states of 2,000 sites overlap by less than 1e-308, and the trial returned 0. See section 6 |
| 10 | cl-falsify and cl-isaac are in Quicklisp | mine | Verified in the dist of 2026-12-26 |
| 11 | CL-OQS states its jumps as rates and operators | roadmap line | Verified in its pitch. Its repository is public, so the new line links it |
| 12 | EigenLisp's standard libraries will have native linear algebra | yours | Verified as a published plan: phase 4 of its design specification lists it. Not built yet |
| 13 | SBCL's trouble with large fractions may be gone | mine | **False.** Milestone 1's script exhausts the heap on 2.7.0 too, at the same addition. The exact tests stay in integers |

**arXiv versions.** I compared none of these with the published text, so whether
they differ is **not determined**. The comments suggest small differences at
most.

| Source | Last version | Published |
| --- | --- | --- |
| Schollwöck, arXiv:1008.3477 | v2, 3 January 2011, "final version" | *Ann. Phys.* 326, 96 (2011) |
| Ferris and Vidal, arXiv:1201.3974 | v3, 10 April 2012, "minor changes" | *Phys. Rev. B* 85, 165146 (2012) |
| Verstraete and Cirac, arXiv:cond-mat/0505140 | v6, 12 February 2006, no comment | *Phys. Rev. B* 73, 094423 (2006) |
| Garnerone and others, arXiv:0908.3877 | v2, 3 March 2010, "accepted for publication" | *Phys. Rev. A* 81, 032336 (2010) |
| Mezzadri, arXiv:math-ph/0609050 | v2, 27 February 2007, "corrected typos" | *Notices AMS* 54, 592 (2007) |

## 4. Design

### Packages and files

```
src/random.lisp        cl-dmrg/random: random sources, normal deviates
src/states.lisp        cl-dmrg/states: the class, constructors, canonical forms
src/measurements.lisp  cl-dmrg/states: overlaps, means, correlations, entropy
src/sampling.lisp      cl-dmrg/states: drawing outcomes
tests/random.lisp, tests/states.lisp, tests/measurements.lisp, tests/sampling.lisp
```

New generic functions go in `cl-dmrg/generic-interface`, as in milestone 1.

### The class

`matrix-product-state` is a `standard-class` instance that holds its tensors
and the site of its orthogonality centre.

- **There is always a centre.** Every constructor returns a state in canonical
  form with the centre at site 0. Left-canonical is then the centre at the last
  site, right-canonical at site 0, and mixed-canonical anywhere between. In the
  textbooks the last tensor of a left-canonical state is orthonormal too; here
  it holds the norm.
- **States don't change.** Moving the centre or truncating returns a new state,
  which shares the tensors that stayed the same. `site-tensor` returns a copy,
  so nothing you do to it can break a state's canonical form. This follows
  milestone 1, where no two tensors share storage that you can reach.
- **Every tensor has three indices.** The bonds at the two ends have dimension
  1, so no loop needs a special case.
- Sites may have different dimensions. A chain of one site is allowed.
- **The zero vector is a state too,** since `scale` by 0 and a dense vector of
  zeros both lead to it. Its norm and its overlaps are 0, and truncating it
  loses nothing. It has no mean, correlation, Schmidt value, entropy or outcome,
  and can't be normalised; those signal `argument-error`.

### Exported names

| Package | Names |
| --- | --- |
| `cl-dmrg/random` | `make-random-source` |
| `cl-dmrg/states` | `matrix-product-state`, `matrix-product-state-p`, `make-matrix-product-state`, `product-state`, `random-matrix-product-state`, `matrix-product-state-from-vector` |
| `cl-dmrg/generic-interface` | `site-count`, `site-dimensions`, `bond-dimensions`, `site-tensor`, `dense-vector`, `amplitude`, `orthogonality-centre`, `move-centre`, `truncate-bonds`, `normalize`, `expectation-value`, `correlations`, `schmidt-values`, `entanglement-entropy`, `entanglement-entropies`, `draw-outcomes` |
| New methods for states | `norm`, `inner-product`, `scale`, `conjugate-entries` |

`random-state` and `make-random-state` would be natural names, but both belong
to Common Lisp.

### How it would read

```lisp
(let* ((source (make-random-source 42))
       (psi (random-matrix-product-state (make-list 40 :initial-element 2) 16 source))
       (x #2A((0 1) (1 0)))
       (z #2A((1 0) (0 -1))))
  (multiple-value-bind (phi lost) (truncate-bonds psi :maximum-bond 8)
    (list lost                                      ; the share of the squared norm dropped
          (inner-product psi phi)
          (expectation-value phi `((3 ,z)))         ; at one site
          (expectation-value phi `((3 ,x) (4 ,z) (9 ,x))) ; a product at three
          (correlations phi z z)                    ; a 40 x 40 array
          (entanglement-entropy phi 20)             ; in nats
          (draw-outcomes phi 100 source))))         ; 100 vectors of 40 integers
```

- **An operator** is a square array or nested lists, rows for the result and
  columns for the argument. `expectation-value` takes a product of one-site
  operators at different sites, which covers local means, two-point functions
  and strings. *Left out:* operators on two sites at once. They are sums of
  products, and M3's operators will take them directly.
- **`correlations`** gives ⟨AᵢBⱼ⟩ for all pairs, and ⟨AB⟩ at one site when i = j.
  The product ⟨Aᵢ⟩⟨Bⱼ⟩ isn't subtracted.
- **`amplitude`** takes an outcome as a sequence. `element` with one subscript
  for each site would read better, but a call may be limited to as few as 49
  arguments ([CLHS](https://www.lispworks.com/documentation/HyperSpec/Body/v_call_a.htm)).
- **`draw-outcomes`** measures every site in its own basis. *Left out:* other
  bases, and measuring only some of the sites.
- **Sums of states** wait for M3, which needs the same construction for
  operators.

### What changes in milestone 1's code

No exported name of milestone 1 changes or goes. Three things do change:

1. The docstrings of `norm`, `inner-product`, `scale` and `conjugate-entries`,
   and the text of their argument errors, will name states as well as tensors.
2. The internal function that multiplies a factor by its singular values will be
   shared with the new package, and will be told which operator called it.
3. The system `cl-dmrg` will depend on cl-isaac (choice 3a).

### Conditions

Milestone 1's are enough. `argument-error` covers a site or cut that isn't in
the chain, a site named twice, an operator of the wrong shape, a source that
returns something outside [0, 1), and what the zero state doesn't have. `index-mismatch` covers neighbours whose bonds don't agree, and two
states with different sites. `out-of-range` covers a norm or an overlap too
large for a double-float.

## 5. Algorithms

### Moving the centre

To go right from site k, factor its tensor as QR with the left bond and the site
as rows. Q stays, and R is multiplied into the tensor at k + 1. To go left, do
the same with LQ. Bonds keep their size, except that a bond larger than its
neighbours allow shrinks to fit. With a limit, the singular value decomposition
takes the place of QR and LQ, and the singular values go with the centre.

### Truncating

`move-centre` with a limit truncates the cuts it crosses. `truncate-bonds` takes
them all: it moves the centre to the last site without truncating, and comes
back to site 0 truncating at each cut. Both take milestone 1's three limits,
applied at each cut, and return the state and the share w of the squared norm
that was lost in all.

That share is exact, up to rounding. At each cut the state is replaced by its
orthogonal projection onto the Schmidt vectors kept on one side. Those kept at
the next cut lie in the span of the ones before, so the parts dropped at
different cuts are orthogonal to one another, and their squared norms add. With
wₖ the relative weight that milestone 1 reports at each cut,

    1 − w = Π (1 − wₖ),   and   ‖ψ − φ‖² = w ‖ψ‖².

The code adds w ← w + (1 − w) wₖ, which keeps small weights accurate. The result
isn't the best state of its size: truncating cut by cut never is, and the
variational method that improves on it isn't in this milestone.

### From a dense vector and back

Split off one site at a time from the right, by singular value decompositions.
The last site varies fastest, as in milestone 1 and in hyperlattices' trains.
`:maximum-discarded-weight` is 1e-28 here by default, and `nil` keeps
everything. The error it allows is at most 1e-14 of the norm at each cut, about
what rounding costs: the trial's round trips were off by 3e-14 at 12
sites. It found the right bonds for GHZ, W and a random state of bond
dimension 3. A state whose true Schmidt values reach below 1e-14 of the norm
needs `nil`.

### Random states

For each site, fill a matrix with independent normal deviates, take its LQ
factorisation, and keep the orthonormal factor. The state then has norm 1 and
its centre at site 0. Real or complex is the caller's choice. The deviates come
from uniform numbers by Box and Muller's formula, whose sine and logarithm may
differ in the last digit between Lisps, so the same seed gives the same state
only to rounding.

### Measurements

- **Overlaps** go through the chain from site 0, at about 2dNχ³
  multiplications.
- **Means** put the centre at the first operator, and need only the sites from
  there to the last one. The centre's tensor is divided by its norm first.
- **Correlations** reuse the partial sums along each row, so N sites cost about
  N² steps and not N³. That is still slow for long chains: by the trial's
  overlap times, about half a minute for 100 sites at bond 64 on SBCL (an
  estimate). `:sites` picks some of them.
- **Entropy** is −Σ p ln p over the squared Schmidt values, normalised to add up
  to 1. `entanglement-entropies` takes every cut in one sweep.

### Sampling

With the centre at site 0, go from left to right. At each site the squared
norms of the d parts of the tensor are the probabilities of its outcomes, given
those already drawn. One random number picks one, and the part picked, divided
by its norm, goes into the next tensor. An outcome of probability zero is never
returned, even when rounding leaves the random number beyond the last one.

## 6. Numerical limits

- **Range.** Milestone 1 scales every contraction. Overlaps also carry a power
  of two of their own along the chain. Without it, small entries are lost well
  before the result itself leaves the range. A final result below 1e-308 is 0,
  as in milestone 1, and nothing says so. *Left out:* returning the logarithm of
  an overlap. If you want it for long chains, it is a small addition.
- **Rounding.** Errors grow with the length of the chain and the number of
  sweeps. In the trial, 100 sweeps there and back over 20 sites moved the norm
  by 3e-14. No bound is promised; the tests use measured tolerances.
- **Dense vectors** hold all dᴺ entries, so they stop at the memory you have.
- **Speed.** Trial, on SBCL, 100 sites of dimension 2, complex, in seconds:

| Bond | Random state | Overlap | Centre from end to end | Truncation to half | One sample |
| --- | --- | --- | --- | --- | --- |
| 16 | 0.02 | 0.01 | 0.01 | 0.04 | 0.002 |
| 32 | 0.12 | 0.06 | 0.08 | 0.23 | 0.004 |
| 64 | 0.61 | 0.31 | 0.47 | 1.5 | 0.010 |

## 7. Tests, and how each can fail

Milestone 1's three rules hold: references that share no code with the library,
measured tolerances, and a deliberate break for every test. The reference for a
state is its dense vector, summed from its tensors in exact integers, for chains
of up to about 8 sites. States are random, real and complex, with sites of
dimension 1 to 4 and chains from 1 site up.

| Test | Reference | A break it must catch |
| --- | --- | --- |
| Dense round trip, up to 12 sites | the input vector | sites in reverse order; a singular value left out |
| Tensors left of the centre have orthonormal columns, those right of it orthonormal rows | exact products | the centre recorded one site off |
| Moving the centre leaves the vector as it was | exact vector | R multiplied into the wrong side |
| The share lost equals the true distance, for each kind of limit | exact vectors | weights simply added; the centre not moved first |
| Bonds of GHZ, W and singlet pairs | 2; 2; 2 and 1 in turn | the default limit removed |
| Overlap conjugates its first state | exact sum | the conjugation left out |
| Means of one, two and three operators, not Hermitian and with complex entries | exact sum | an operator transposed; the norm not divided out |
| Correlations for i < j, i = j and i > j, with A and B different | exact sum | A and B exchanged below the diagonal |
| Schmidt values and entropy of GHZ, W and singlet pairs | closed forms | cut k taken for cut k + 1; logarithms to base 2 |
| The outcome for given random numbers | exact conditional probabilities | `<` for `<=` at an edge; probabilities not made conditional |
| Outcomes of probability zero never come, with random numbers next to 0 and 1 | GHZ and product states | the fallback returns the last outcome whatever its weight |
| Frequencies of 16 outcomes in 10,000 draws, seeds recorded | exact probabilities, by binomial tails at 1e-6 over all 16 | a biased source |
| Same seed, same numbers; random tensors orthonormal; one-site amplitudes uniform | cl-isaac's words; exact products; binomial tails | uniform deviates in place of normal ones |
| No operation changes its arguments, and changing a `site-tensor` changes no state | the vector before | a tensor handed out without copying |
| Entries near 1e300 and 1e-300; product states of 3,000 sites; norms too large | closed forms; `out-of-range` | the power of two not carried |
| Wrong arguments signal the condition stated | the condition and its slots | a check removed |

On SBCL the numerical tests also run with underflow, overflow and invalid
trapped, as in milestone 1. No test reads a text file, so line endings don't
matter. No LispWorks run is asked for before M7.

## 8. Steps

Each step ends with a pushed commit on this pull request, with its tests.

1. **Corrections.** BUILD-PLAN.md as section 1 says; the pitch by choice 4;
   cl-falsify from Quicklisp in the README, system definition and CI; CI on SBCL
   2.7.0; version 0.0.2.
2. **Random source**, the new generic functions, and the class with
   `make-matrix-product-state` and `product-state`.
3. **Canonical forms:** moving the centre, truncating, normalising (F2.2). This
   comes before the rest of F2.1, whose results rely on it.
4. **Dense vectors and random states** (the rest of F2.1).
5. **Measurements** (F2.3).
6. **Sampling** (F2.4).
7. **Close.** Tolerances and timings measured on all seven Lisps, in
   `notes/m2-measurements.md`; branch coverage with each gap explained; every
   deliberate break caught; README, changelog and site. Then the pull request is
   marked ready for your review. You merge and tag.

If the share lost doesn't match the true distance within tolerance in step 3, I
stop and bring you the numbers, because M4 and M5 rest on it.

## 9. What this fixes for later milestones

- **M3** gives its operators a second index at each site, and can reuse the
  bond names, the sweeps and the truncation.
- **M4** reads the two-site tensor straight from `contract`, and updates its
  tensors in private during a sweep, so that states can stay unchanging without
  a copy at each step.
- **M5** gets its norm drift from the share lost.
- **M6** converts hyperlattices' trains site by site; the order of sites agrees.
- **D1, D2 and D3 stay open.** Nothing here constrains them.
- **EigenLisp:** the code to replace later stays where it is now, in
  milestone 1's arithmetic and decompositions. This milestone adds none.

## 10. What approval covers

- Building steps 1 to 7 on this pull request.
- Installing, in Claude's workspace only: the other five Lisps that CI uses,
  and Java 25 for ABCL.
- Choices 1 to 4 as recommended, unless you say otherwise.

It does not cover merging, tagging, or any later milestone.

## 11. Sources

- U. Schollwöck, arXiv:1008.3477v2, sections 4.1.3 and 4.5.1: read in the parts
  used.
- F. Verstraete and J. I. Cirac, arXiv:cond-mat/0505140v6, Lemma 1: read.
- A. J. Ferris and G. Vidal, arXiv:1201.3974v3: read for the method and its
  cost.
- S. Garnerone, T. R. de Oliveira and P. Zanardi, arXiv:0908.3877v2: read for
  the definition of the ensemble.
- F. Mezzadri, arXiv:math-ph/0609050v2: abstract only.
- ITensorMPS.jl at 90a776e, `src/abstractmps.jl`, `src/mps.jl` and
  `src/dmrg.jl`; TeNPy at 165741f, `tenpy/networks/mps.py`: read for their
  conventions. No code is taken from either.
- The maintainer's cl-isaac 2.1.2, cl-falsify 0.1.3, cl-oqs 1.0.0 and
  hyperlattices, and EigenLisp's design specification at f34d8dd: read in the
  parts cited.
- SBCL's [news](https://www.sbcl.org/news.html), for the date of 2.7.0.
