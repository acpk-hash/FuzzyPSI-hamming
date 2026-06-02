#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAO_SRC="$ROOT_DIR/baselines/gao"
GAO_BUILD="${GAO_BUILD_DIR:-$GAO_SRC/build}"
JOBS="${JOBS:-$(nproc)}"

mkdir -p "$GAO_BUILD"

cat <<EOF
[build_gao] the integrated Gao baseline still depends on local external libraries.
[build_gao] set GAO_LIBOTE_DIR, GAO_LIB_ROOT, and IPCL_DIR before building.
[build_gao] optional overrides: BLAKE3_LIB, GMPXX_LIB, GMP_LIB.
[build_gao] source: $GAO_SRC
[build_gao] build:  $GAO_BUILD
EOF

: "${GAO_LIBOTE_DIR:?set GAO_LIBOTE_DIR to the directory containing the libOTe CMake package}"
: "${GAO_LIB_ROOT:?set GAO_LIB_ROOT to the directory containing cryptoTools and libsodium}"
: "${IPCL_DIR:?set IPCL_DIR to the directory containing the IPCL CMake package}"

cmake -S "$GAO_SRC" -B "$GAO_BUILD" \
  -DCMAKE_BUILD_TYPE="${CMAKE_BUILD_TYPE:-Release}" \
  -DGAO_LIBOTE_DIR="$GAO_LIBOTE_DIR" \
  -DGAO_LIB_ROOT="$GAO_LIB_ROOT" \
  -DIPCL_DIR="$IPCL_DIR" \
  -DBLAKE3_LIB="${BLAKE3_LIB:-$GAO_SRC/BLAKE3/libblake3.so}" \
  -DGMPXX_LIB="${GMPXX_LIB:-/lib/x86_64-linux-gnu/libgmpxx.a}" \
  -DGMP_LIB="${GMP_LIB:-/lib/x86_64-linux-gnu/libgmp.a}"
cmake --build "$GAO_BUILD" -j "$JOBS"

echo "[build_gao] build completed in $GAO_BUILD"
