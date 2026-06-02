#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export FPSI_OUTPUT_DIR="${FPSI_OUTPUT_DIR:-$ROOT_DIR/out/demo_data}"
mkdir -p "$FPSI_OUTPUT_DIR"

python3 "$ROOT_DIR/python/prepare_mnist_data.py" "$@"
