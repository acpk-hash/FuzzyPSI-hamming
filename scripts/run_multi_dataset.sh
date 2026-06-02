#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export FPSI_OUTPUT_DIR="${FPSI_OUTPUT_DIR:-$ROOT_DIR/out/multi_dataset}"
export FPSI_BUILD_DIR="${FPSI_BUILD_DIR:-$ROOT_DIR/build}"

if [[ ! -x "$FPSI_BUILD_DIR/fpsi_receiver" || ! -x "$FPSI_BUILD_DIR/fpsi_sender" ]]; then
  bash "$ROOT_DIR/scripts/build_release.sh"
fi

if [[ -z "${LFW_FEATURES_PATH:-}" && -z "${JUSTITIA_FEATURES_PATH:-}" ]]; then
  echo "[run_multi_dataset] set at least one of LFW_FEATURES_PATH or JUSTITIA_FEATURES_PATH" >&2
  exit 1
fi

python3 "$ROOT_DIR/python/run_multi_dataset.py"
