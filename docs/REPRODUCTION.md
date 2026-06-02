# Reproduction Guide

## 1. Build the main implementation

Set the dependency roots and build:

```bash
export VOLEPSI_ROOT=/path/to/volepsi/install
export LIB_ROOT=/path/to/prebuilt/libs
export SEAL_ROOT=/path/to/SEAL
export BANDOKVS_ROOT=/path/to/bandokvs
export VOLEPSI_SOURCE_ROOT=/path/to/volepsi/source   # optional

bash scripts/check_env.sh
bash scripts/build_release.sh
```

## 2. Run the protocol smoke test

```bash
bash scripts/run_smoke_test.sh 23458
```

## 3. Run local correctness checks

```bash
bash scripts/run_correctness_test.sh
./build/test_okvs_vole
```

## 4. Reproduce the main synthetic experiments

### Build Gao for direct comparison

```bash
export GAO_LIBOTE_DIR=/path/to/libOTe/cmake/package
export GAO_LIB_ROOT=/path/to/lib/root
export IPCL_DIR=/path/to/ipcl/cmake/package
bash scripts/build_gao.sh
```

### Balanced / unbalanced comparison against Gao

```bash
export GAO_ROOT=/path/to/gao/build
bash scripts/run_comparison.sh
```

### Selected full sweep

```bash
bash scripts/run_full_sweep.sh
```

### Extended threshold sweep

```bash
export GAO_ROOT=/path/to/gao/build
bash scripts/run_delta_sweep_full.sh
```

### Additional sensitivity runs

```bash
bash scripts/run_sensitivity.sh
```

## 5. Run real-data evaluation

Configure local feature files first:

```bash
export LFW_FEATURES_PATH=/path/to/lfw_all_features.npz
export JUSTITIA_FEATURES_PATH=/path/to/lfw_clean_embeddings.p
```

Then run one of the following:

```bash
bash scripts/run_real_data_eval.sh --dataset lfw --dim 128
bash scripts/run_lfw_experiment.sh
bash scripts/run_multi_dataset.sh
```

## 6. Generated outputs

By default, generated outputs are written under `out/`. The tracked release results under `results/` are the clean processed files intended for readers and should not be overwritten unless you are intentionally regenerating the shipped bundle.
