#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export FPSI_OUTPUT_DIR="${FPSI_OUTPUT_DIR:-$ROOT_DIR/out/lfw_experiment}"
export FPSI_BUILD_DIR="${FPSI_BUILD_DIR:-$ROOT_DIR/build}"

if [[ ! -x "$FPSI_BUILD_DIR/fpsi_receiver" || ! -x "$FPSI_BUILD_DIR/fpsi_sender" ]]; then
  bash "$ROOT_DIR/scripts/build_release.sh"
fi

if [[ -z "${LFW_FEATURES_PATH:-}" ]]; then
  echo "[run_lfw_experiment] set LFW_FEATURES_PATH to a local lfw_all_features.npz file" >&2
  exit 1
fi

python3 "$ROOT_DIR/python/run_lfw_experiment.py"
