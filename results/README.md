# FuzzyPSI-Hamming Experimental Results

Reproducible experimental data for "Efficient and Scalable Fuzzy Private Set Intersection via Compact Fuzzy Mapping" (T-IFS-23885-2025).

## Hardware
- Intel Xeon Gold 6230R @ 2.10GHz, 256GB RAM
- Single-threaded, LAN (10Gbps, 0.02ms RTT)

## Files

| File | Description |
|------|-------------|
| `full_sweep_results.csv` | Parameter sweep: d∈{128,256,512}, δ∈{4,8,16}, m=n∈{256,1024,4096} |
| `real_data_results.csv` | Correctness on binarized embeddings (100% recall, 0 FP) |
| `lfw_results.csv` | LFW face recognition TAR/FAR at various thresholds |
| `multi_dataset_results.csv` | Multi-dataset evaluation (LFW, Justitia-style embeddings, synthetic clustered data) |

## Key Results

### vs Gao et al. [ASIACRYPT 2024] (d=128, δ=4)
| m=n | Gao Comm | Ours Comm | Reduction | Gao Time | Ours Time | Speedup |
|-----|----------|-----------|-----------|----------|-----------|---------|
| 256 | 91.90 MB | 1.649 MB | **55.7×** | 3.859s | 1.05255s | **3.66×** |
| 1024 | 367.54 MB | 5.04278 MB | **72.9×** | 15.087s | 1.23972s | **12.16×** |
| 4096 | 1470.10 MB | 18.6178 MB | **79.0×** | 59.117s | 4.21043s | **14.04×** |

### Real-World Face Recognition (LFW, m=n=512)
| d | δ | TAR | FAR | Comm | Time | Gao feasible? |
|---|---|-----|-----|------|------|---------------|
| 128 | 45 | 93.7% | 2.1% | 2.78 MB | 1.05s | **NO** (needs d>368) |
| 512 | 185 | 94.9% | 1.0% | 10.85 MB | 1.23s | **NO** (needs d>1488) |

### Expansion Rate Comparison (vs Gao et al. Table 2)
| Fmap | Distance | rate_S | rate_R | Assumption |
|------|----------|--------|--------|------------|
| Gao UniqC | Hamming | d | δ+1 | R. UniqC (d>8δ+8) |
| **Ours E-LSH** | Hamming | **L=O(log n)** | **L=O(log n)** | **None** |

## Reproduction
```bash
cd /path/to/FuzzyPSI-hamming
bash scripts/build_release.sh
bash scripts/run_correctness_test.sh
bash scripts/prepare_demo_data.sh
./build/test_real_data out/demo_data
bash scripts/run_full_sweep.sh
```
