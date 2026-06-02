# Supplement Package Notes

This directory is reserved for items that are too large, too dependency-heavy, or too license-sensitive for the minimal main GitHub repository path.

## Intended contents

The current release layout keeps the direct Gao baseline in the main repository and treats the following items as supplement candidates:
- the heavier `blass_noubir_fpsi/fuzzyPSICode` baseline tree from the original workspace;
- large redistributable preprocessed data bundles, if redistribution is permitted;
- reviewer-oriented manifests, setup notes, or archives that are not required for the default build path.

## Packaging boundary

The main repository is expected to include:
- the Hamming-FPSI implementation under `src/`, `tests/`, `scripts/`, and `python/`;
- the direct Gao baseline under `baselines/gao/`;
- tracked result summaries under `results/`.

The supplement package should carry anything that would otherwise make the main repository substantially larger or harder to build.
