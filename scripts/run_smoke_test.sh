#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
PORT="${1:-23458}"
LOG_DIR="${LOG_DIR:-$ROOT_DIR/out/smoke_test}"

mkdir -p "$LOG_DIR"

if [[ ! -x "$BUILD_DIR/fpsi_receiver" || ! -x "$BUILD_DIR/fpsi_sender" ]]; then
  bash "$ROOT_DIR/scripts/build_release.sh"
fi

receiver_log="$LOG_DIR/receiver_default_port${PORT}.log"
sender_log="$LOG_DIR/sender_default_port${PORT}.log"

"$BUILD_DIR/fpsi_receiver" "$PORT" >"$receiver_log" 2>&1 &
receiver_pid=$!

cleanup() {
  if kill -0 "$receiver_pid" 2>/dev/null; then
    kill "$receiver_pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT

sleep 1
"$BUILD_DIR/fpsi_sender" 127.0.0.1 "$PORT" >"$sender_log" 2>&1
wait "$receiver_pid"
trap - EXIT

echo "Smoke test completed."
echo "Receiver log: $receiver_log"
echo "Sender log:   $sender_log"
grep -E "参数:|总计:|时间:|通信:|潜在匹配|协议执行完成" "$receiver_log" || true
grep -E "参数:|总计:|时间:|通信:|协议执行完成" "$sender_log" || true
