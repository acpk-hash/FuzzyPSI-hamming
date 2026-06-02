# FuzzyPSI-hamming

This repository contains the release code and experiment package for Hamming-distance fuzzy private set intersection (FPSI) based on E-LSH candidate generation and exact cryptographic verification.

The release is organized around three goals:
- building and running the main Hamming-FPSI implementation;
- reproducing the balanced, unbalanced, and threshold-sweep experiments reported in the paper;
- running the real-data evaluation pipeline on binarized embedding datasets such as LFW.

## Repository layout

```text
.
├── CMakeLists.txt
├── ARTIFACT.md
├── src/                  # main C++ implementation
├── tests/                # correctness and real-data test programs
├── scripts/              # build and experiment entrypoints
├── python/               # real-data and end-to-end evaluation helpers
├── baselines/            # integrated baseline code and notes
├── results/              # tracked result files used in the release
├── docs/                 # reproduction, datasets, and comparison notes
├── data/                 # optional sample/public data helpers
└── supplement/           # notes for heavy or license-sensitive add-ons
```

## Main components

- `src/fpsi_sender.cpp`, `src/fpsi_receiver.cpp`: sender/receiver programs for the main protocol.
- `tests/test_correctness.cpp`: correctness-oriented protocol test.
- `tests/test_okvs_vole.cpp`: OKVS-VOLE component test.
- `tests/test_real_data.cpp`: evaluation path for prepared binary datasets.
- `baselines/gao/`: integrated Gao et al. baseline tree for direct Hamming-FPSI comparison.

## Dependencies

The main build expects the following libraries to be available locally:
- Microsoft SEAL
- libOTe / cryptoTools / coproto / macoro / volePSI
- Band OKVS

Dependency roots are passed through environment variables and forwarded to CMake:
- `VOLEPSI_ROOT`
- `LIB_ROOT`
- `SEAL_ROOT`
- `BANDOKVS_ROOT`
- `VOLEPSI_SOURCE_ROOT` (optional)

## Quick start

### 1. Check the environment

```bash
bash scripts/check_env.sh
```

### 2. Build the main project

```bash
bash scripts/build_release.sh
```

### 3. Run the smoke test

```bash
bash scripts/run_smoke_test.sh 23458
```

### 4. Run a correctness check

```bash
bash scripts/run_correctness_test.sh
```

## Comparison and sweep scripts

- `bash scripts/run_comparison.sh` — ours vs Gao in the main balanced/unbalanced settings.
- `bash scripts/run_full_sweep.sh` — selected parameter sweep for the main implementation.
- `bash scripts/run_delta_sweep_full.sh` — extended threshold sweep for ours and Gao.
- `bash scripts/run_sensitivity.sh` — additional local sensitivity runs.
- `bash scripts/run_gao_unbalanced.sh` — Gao baseline on unbalanced settings.

The baseline wrappers expect `GAO_ROOT` to point to a built Gao directory if `baselines/gao/build/main` is not already present.

## Real-data evaluation

The Python evaluation scripts use local pre-extracted features rather than redistributing raw datasets inside the repository. Configure the dataset paths before running them.

Environment variables:
- `LFW_FEATURES_PATH`
- `JUSTITIA_FEATURES_PATH`
- `FPSI_BUILD_DIR` (optional, defaults to `build/`)
- `FPSI_OUTPUT_DIR` (optional, defaults to `out/...` depending on the script)

Examples:

```bash
bash scripts/run_real_data_eval.sh --dataset lfw --dim 128
bash scripts/run_lfw_experiment.sh
bash scripts/run_multi_dataset.sh
```

See `docs/DATASETS.md` for expected file formats and release policy.

## Results

Clean tracked result files are shipped in `results/`.

- `results/full_sweep_results.csv`
- `results/real_data_results.csv`
- `results/lfw_results.csv`
- `results/multi_dataset_results.csv`

See `docs/RESULTS.md` for a description of each file and how it maps to the reported experiments.

## Notes on baselines

The direct in-repo runtime baseline is Gao et al. under `baselines/gao/`. Additional baseline artifacts are documented in `baselines/README.md` and `docs/COMPARISON.md`. Heavier or less directly comparable artifacts are intended for the supplementary package rather than the minimal GitHub release path.

## Citation

If you use this code or result bundle, please cite the accompanying paper version used for release.
