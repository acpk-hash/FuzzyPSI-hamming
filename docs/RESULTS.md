# Result Files

The `results/` directory contains the clean processed outputs selected for the public release.

## Files

- `full_sweep_results.csv` — selected synthetic parameter sweep results.
- `real_data_results.csv` — protocol correctness results on prepared binary embedding data.
- `lfw_results.csv` — LFW-oriented evaluation output.
- `multi_dataset_results.csv` — aggregate output for multi-dataset evaluation.

## Intended use

These files are the release-ready summaries for readers who want the processed outputs without rerunning the full experiment suite. New runs launched through `scripts/` write to `out/` by default.

## Mapping to the paper

The exact mapping between a release CSV and a paper table may depend on the final manuscript organization, but the shipped results cover the same categories used in the evaluation:
- balanced and unbalanced synthetic comparisons;
- threshold sensitivity / sweep experiments;
- real-data and application-level evaluation;
- cross-dataset summaries where applicable.
