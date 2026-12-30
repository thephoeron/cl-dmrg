# Milestone 2 measurements

Date: 2026-12-30 · Author: Claude (Anthropic) · Orchestrator and maintainer:
"the Phoeron" Colin J.E. Lupton

What was measured on the code of [M2-PLAN.md](M2-PLAN.md), on one Linux x86-64
virtual machine with four cores. Times on another machine will differ.

## The condition in step 3

**It holds.** The plan was to stop if the share of the squared norm that a
truncation reports weren't the true one. Over 200 random states, truncated at
every bond or at some, by each kind of limit, the two agree within the tests'
tolerance on all seven Lisps. The largest difference measured is in the next
table.

## Accuracy

The largest errors on random states of 1 to 6 sites, of dimensions 1 to 4,
against sums in exact integers. An error is relative to the norm of the state,
in units of its size times 2⁻⁵³, where the size is the number of sites times the
largest number of rows of a tensor. From
[tests/tools/states.lisp](../tests/tools/states.lisp), with 1,500 states on
SBCL 2.7.0.

| Operation | Largest error |
| --- | --- |
| `make-matrix-product-state` | 5.23 |
| `move-centre`, from end to end | 1.87 |
| share lost, as a square root | 4.16 |
| `dense-vector` | 0.44 |
| `matrix-product-state-from-vector` | 2.58 |
| `inner-product` | 0.95 |
| `expectation-value` | 4.00 |

The tests allow 20, about four times the worst. With 100 states, the other six
Lisps give the same largest errors as one another: 1.60 for the first row, and
less for the rest.

A hundred journeys of the centre there and back over 20 sites, at bond 8, moved
the norm by at most 3.4 · 10⁻¹⁴ on any of the seven, and the overlap with the
first state by as much.

## Time

Processor seconds on complex states of sites of dimension 2. "Truncation" is to
half the bond, and "entropies" is `entanglement-entropies`, for every cut.

A hundred sites on SBCL 2.7.0, alone on the machine. Each figure is the smallest
of at least six runs, because the speed of the machine itself changed by up to
2 times between them:

| Bond | Random state | Overlap | Centre from end to end | Truncation | Entropies | 10 outcomes |
| --- | --- | --- | --- | --- | --- | --- |
| 16 | 0.05 | 0.02 | 0.03 | 0.10 | 0.12 | 0.02 |
| 32 | 0.24 | 0.08 | 0.15 | 0.58 | 0.67 | 0.04 |
| 64 | 0.60 | 0.32 | 0.63 | 3.0 | 3.0 | 0.09 |

The plan gives 1.5 seconds for truncation at bond 64. That trial left out the
centre's first journey to the last site, which takes 0.6 here. The machine's
uneven speed may account for the rest, but I haven't shown that it does.

No other library's times stand beside these. The same operations in ITensor or
TeNPy would be the comparison, and it hasn't been made.

Twenty sites at bond 16. The six other Lisps ran at once, so their figures are
rough:

| Lisp | Random state | Overlap | Centre from end to end | Truncation | Entropies | 10 outcomes |
| --- | --- | --- | --- | --- | --- | --- |
| SBCL 2.7.0 | 0.010 | 0.004 | 0.007 | 0.024 | 0.023 | 0.004 |
| CMUCL 21f | 0.017 | 0.006 | 0.007 | 0.025 | 0.033 | 0.014 |
| Clozure CL 1.14 | 0.034 | 0.017 | 0.025 | 0.10 | 0.12 | 0.03 |
| ECL 21.2.1 | 0.12 | 0.07 | 0.10 | 0.40 | 0.38 | 0.06 |
| ABCL 1.10.0, Java 25 | 0.23 | 0.03 | 0.04 | 0.17 | 0.18 | 0.03 |
| CLISP 2.49.93+ | 1.0 | 0.43 | 0.55 | 2.1 | 2.2 | 0.25 |
| Clasp 3.0.1-432 | 0.81 | 0.57 | 0.77 | 2.3 | 2.5 | 0.35 |

## Tests

The suite of 78 tests, 1,837 trials, passes on all seven Lisps. It takes from 42
seconds on Clozure CL to about two minutes on Clasp.

All 115 deliberate breaks are caught. Three weren't at first, and the tests now
notice them: a condition that isn't a `dmrg-error`, an error that names the
wrong operator, and a state that hands out its own tensors.

A second reading of the tests found checks that couldn't fail as written, and
that no break had shown. One compared a value with itself, and one only counted
the bonds of a truncated GHZ state. Means and correlations were never run in the
test that no operation changes a state, because none of its states had the
dimensions that it asked for. Several comparisons of lists passed when the list
found was too short. And nothing tested that a tie tolerance, or a limit on the
weight, does its work on a state. All are mended, with six more breaks. None of
them hid a fault in the library.

### Coverage

On SBCL the suite reaches every branch of the new files.
[tests/tools/coverage.lisp](../tests/tools/coverage.lisp) found one case that no
test reached, a tie parted while converting a dense vector. It has a test now.
What remains is in milestone 1's files and explained in
[its measurements](m1-measurements.md#coverage). The tool also marks constant
default values of keyword arguments as not executed, though the tests use them.

## Faults found on the way

- **ABCL 1.10.0** says that a single-float is of the type
  `(double-float 0d0 (1d0))`. A random source that returned single-floats was
  accepted there. The library now checks the type and the range apart.
- **SBCL 2.7.0** goes on giving the old answer from `subtypep` after a condition
  is defined again with other parents, which 2.6.11 didn't. It hid one
  deliberate break. The library isn't affected.
- **SBCL 2.7.0** still exhausts its heap while adding large fractions, at the
  same addition as 2.6.11. The tests' exact arithmetic stays in integers.

I reported none of these to their projects.

## What differs from the plan

- `move-centre`, `truncate-bonds` and `matrix-product-state-from-vector` return
  a third value: whether truncation parted two tied Schmidt values, as
  milestone 1's `svd-split-tie-p` says for one bond.
- The new package shares more of milestone 1's internal functions than the one
  the plan named: also those that check lists and limits, and those that make
  and rearrange tensors. No exported name of milestone 1 changed.
