# Artifact Notes

This release package contains the main Hamming-distance FPSI implementation, comparison wrappers, and the result bundle prepared for public release.

## Build

The main project is configured with CMake and expects dependency roots to be provided through environment variables:

- `VOLEPSI_ROOT`
- `LIB_ROOT`
- `SEAL_ROOT`
- `BANDOKVS_ROOT`
- `VOLEPSI_SOURCE_ROOT` (optional)

Recommended build flow:

```bash
bash scripts/check_env.sh
bash scripts/build_release.sh
```

The build script forwards the configured paths into `CMakeLists.txt` and writes binaries into `build/` unless `BUILD_DIR` is overridden.

## Minimal validation

A quick local protocol validation can be run with:

```bash
bash scripts/run_smoke_test.sh 23458
bash scripts/run_correctness_test.sh
```

Generated logs are written under `out/` by default and are not part of the tracked release results.

## Comparison path

The comparison wrappers use the integrated Gao baseline when available. If the Gao baseline has not been built in `baselines/gao/build`, point `GAO_ROOT` to an existing Gao build directory before running:

```bash
export GAO_ROOT=/path/to/gao/build
bash scripts/run_comparison.sh
```

## Real-data path

The repository does not assume that raw datasets or all feature files can be redistributed directly. Real-data evaluation scripts therefore read local feature files through environment variables such as:

- `LFW_FEATURES_PATH`
- `JUSTITIA_FEATURES_PATH`

Examples:

```bash
bash scripts/run_real_data_eval.sh --dataset lfw --dim 128
bash scripts/run_lfw_experiment.sh
bash scripts/run_multi_dataset.sh
```

## Tracked result files

The release includes a clean set of tracked outputs under `results/`. These files are intended for readers who want the final processed tables/CSV summaries without rerunning the full experiment suite.

See `docs/RESULTS.md` for details.
