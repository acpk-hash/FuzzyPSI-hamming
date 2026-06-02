#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

required_tools=(cmake python3)
for tool in "${required_tools[@]}"; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "[check_env] missing required tool: $tool" >&2
    exit 1
  fi
done

required_vars=(VOLEPSI_ROOT LIB_ROOT SEAL_ROOT BANDOKVS_ROOT)
for var in "${required_vars[@]}"; do
  if [[ -z "${!var:-}" ]]; then
    echo "[check_env] environment variable $var is not set" >&2
    exit 1
  fi
done

if [[ -z "${GAO_ROOT:-}" ]]; then
  echo "[check_env] GAO_ROOT is not set; baseline comparison scripts will not work until it is configured" >&2
fi

if [[ -z "${LFW_FEATURES_PATH:-}" ]]; then
  echo "[check_env] LFW_FEATURES_PATH is not set; LFW real-data scripts will need it" >&2
fi

if [[ -z "${JUSTITIA_FEATURES_PATH:-}" ]]; then
  echo "[check_env] JUSTITIA_FEATURES_PATH is not set; Justitia real-data scripts will need it" >&2
fi

echo "[check_env] environment looks ready for building from $ROOT_DIR"
