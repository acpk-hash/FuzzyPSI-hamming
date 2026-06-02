#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
JOBS="${JOBS:-$(nproc)}"

bash "$ROOT_DIR/scripts/check_env.sh"

cmake -S "$ROOT_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE="${CMAKE_BUILD_TYPE:-Release}" \
  -DVOLEPSI_ROOT="$VOLEPSI_ROOT" \
  -DLIB_ROOT="$LIB_ROOT" \
  -DSEAL_ROOT="$SEAL_ROOT" \
  -DBANDOKVS_ROOT="$BANDOKVS_ROOT" \
  -DVOLEPSI_SOURCE_ROOT="${VOLEPSI_SOURCE_ROOT:-}"

cmake --build "$BUILD_DIR" -j "$JOBS"

echo "[build_release] build completed in $BUILD_DIR"
