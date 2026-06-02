# Baseline Comparison Notes

## Direct in-repo runtime baseline

The main direct Hamming-vector FPSI comparison baseline included in this release is Gao et al., integrated under `baselines/gao/`.

The shell wrappers `scripts/run_comparison.sh`, `scripts/run_delta_sweep_full.sh`, and `scripts/run_gao_unbalanced.sh` are written around this baseline.

## Additional baselines

Other baseline artifacts used during revision and reviewer response work are documented in `baselines/README.md`. Some of them target different distance models, different input domains, or much heavier dependency stacks, so they are better treated as supplementary artifacts than as part of the minimal direct-comparison path.

The current release boundary keeps Gao in-tree for direct runtime comparison and leaves the heavier `blass_noubir_fpsi/fuzzyPSICode` tree as a supplement candidate.

## Comparison outputs

Release-facing comparison results are kept separate from generated local logs:
- tracked summaries live in `results/`;
- generated rerun outputs go to `out/`.
