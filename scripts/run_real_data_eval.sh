#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export FPSI_OUTPUT_DIR="${FPSI_OUTPUT_DIR:-$ROOT_DIR/out/e2e}"
export FPSI_BUILD_DIR="${FPSI_BUILD_DIR:-$ROOT_DIR/build}"

if [[ ! -x "$FPSI_BUILD_DIR/fpsi_receiver" || ! -x "$FPSI_BUILD_DIR/fpsi_sender" ]]; then
  bash "$ROOT_DIR/scripts/build_release.sh"
fi

python3 "$ROOT_DIR/python/run_e2e_test.py" "$@"
