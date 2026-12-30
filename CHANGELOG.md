# Changelog

Versions follow [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html).

## 0.0.2 (not released)

The second milestone: matrix product states.

### Added

- Matrix product states in canonical form, with a centre that is tracked:
  `make-matrix-product-state`, `product-state`, `random-matrix-product-state`,
  `matrix-product-state-from-vector` and `dense-vector`.
- `move-centre`, `truncate-bonds` and `normalize`. The first two report the
  exact share of the squared norm that truncation lost.
- Overlaps with `inner-product`; `amplitude`, `expectation-value` and
  `correlations`; `schmidt-values`, `entanglement-entropy` and
  `entanglement-entropies`.
- `draw-outcomes`, which samples measurements of every site.
- `make-random-source`, which gives the same numbers on every Lisp.
- `norm`, `inner-product`, `scale` and `conjugate-entries` take states too.

### Changed

- cl-dmrg depends on cl-isaac, for its random numbers.

## 0.0.1 (not released)

The first milestone of the [build plan](BUILD-PLAN.md): tensors and
decompositions.

### Added

- Dense tensors of double-floats or complex numbers whose indices have names:
  `make-tensor`, `make-index`, `element`, `indices`, `rank`, `size`.
- Contraction by name with `contract`, and `norm`, `inner-product`, `add`,
  `scale` and `conjugate-entries`.
- `permute-indices`, `rename-indices`, `merge-indices` and `split-index`.
- Householder QR and LQ decompositions, `qr` and `lq`.
- The singular value decomposition by one-sided Jacobi rotations, `svd`, with
  truncation by bond dimension, discarded weight and ties, there or later with
  `truncate-decomposition`. `discarded-weight` and `discarded-norm` report what
  was dropped.
- Conditions for wrong arguments, mismatched dimensions, numbers out of range
  and lack of convergence, with the restart `accept-factors`.
- A test suite on cl-falsify, and continuous integration on seven Lisps.
