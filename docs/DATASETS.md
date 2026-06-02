# Dataset Notes

## Release policy

This repository is structured to support real-data evaluation, but the public release path distinguishes between:
- tracked source code and scripts;
- clean processed result files shipped under `results/`;
- large or license-sensitive raw data / feature files, which are expected to remain local or be handled through a supplement package.

## Supported local feature inputs

### LFW

Set:

```bash
export LFW_FEATURES_PATH=/path/to/lfw_all_features.npz
```

Expected content:
- `features`: floating-point embedding array
- `persons`: identity labels or person names

Used by:
- `python/run_e2e_test.py`
- `python/run_lfw_experiment.py`
- `python/run_multi_dataset.py`

### Justitia-style embedding file

Set:

```bash
export JUSTITIA_FEATURES_PATH=/path/to/lfw_clean_embeddings.p
```

Expected content:
- pickle file containing embeddings and labels

Used by:
- `python/run_e2e_test.py`
- `python/run_multi_dataset.py`

## Synthetic and prepared binary data

The release also includes scripts for preparing or consuming binary benchmark-style data. These are useful for correctness and protocol-level tests when full real-data assets are unavailable.

Use:

```bash
bash scripts/prepare_demo_data.sh
```

## Supplement package

If the final release bundle includes redistributable preprocessed data, place the larger assets or manifests under `supplement/` rather than the main tracked repository path. This keeps the main repository practical while preserving the full experiment framework.
