# Baselines

This directory collects the comparison baselines associated with the release package.

## In-repo baseline

- `gao/` — integrated direct Hamming-FPSI runtime baseline used by the main comparison wrappers.

The comparison scripts expect either:
- `baselines/gao/build/main`, or
- `GAO_ROOT` pointing to an already built Gao directory.

To build the in-repo Gao baseline, use `bash scripts/build_gao.sh` after setting:
- `GAO_LIBOTE_DIR`
- `GAO_LIB_ROOT`
- `IPCL_DIR`

## Supplement-oriented baselines

Additional baseline artifacts explored during revision are not all part of the minimal main build path. They may depend on heavier third-party stacks, different data models, or settings that are not direct Hamming-vector FPSI runtime comparisons.

Current supplement candidates from the source workspace include:
- `blass_noubir_fpsi/fuzzyPSICode` — predicate-encryption style baseline tree kept outside the minimal main build path;
- baseline archives or logs under the original `baselines/` workspace that are useful for record-keeping but not needed for the direct Hamming runtime reproduction path.

These baselines should be documented and, where needed, packaged through the supplementary release path rather than forcing them into the minimal public build.
