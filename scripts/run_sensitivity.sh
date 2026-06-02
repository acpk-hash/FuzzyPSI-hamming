#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/sensitivity}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$BUILD_DIR/fpsi_receiver" || ! -x "$BUILD_DIR/fpsi_sender" ]]; then
    bash "$ROOT_DIR/scripts/build_release.sh"
fi

BASE_PORT=24000

run_experiment() {
    local m=$1 n=$2 d=$3 delta=$4 L=$5
    local port=$((BASE_PORT + RANDOM % 1000))
    local tag="m${m}_n${n}_d${d}_delta${delta}_L${L}"
    local rlog="$LOG_DIR/receiver_${tag}.log"
    local slog="$LOG_DIR/sender_${tag}.log"

    echo "Running: m=$m, n=$n, d=$d, delta=$delta, L=$L (port=$port)"

    "$BUILD_DIR/fpsi_receiver" "$port" "$n" "$d" "$delta" "$L" >"$rlog" 2>&1 &
    local rpid=$!

    sleep 1
    "$BUILD_DIR/fpsi_sender" 127.0.0.1 "$port" "$m" "$d" "$delta" "$L" >"$slog" 2>&1
    wait "$rpid" || true

    # Extract results
    local comm=$(grep -oP '通信: \K[0-9.]+' "$slog" | tail -1)
    local time=$(grep -oP '时间: \K[0-9.]+' "$slog" | tail -1)
    local rcomm=$(grep -oP '通信: \K[0-9.]+' "$rlog" | tail -1)
    local rtime=$(grep -oP '时间: \K[0-9.]+' "$rlog" | tail -1)
    local matches=$(grep -oP '找到 \K[0-9]+' "$rlog" || echo "N/A")

    echo "$m,$n,$d,$delta,$L,$comm,$time,$rcomm,$rtime,$matches" >> "$LOG_DIR/results.csv"
    echo "  -> Sender: ${comm:-?} MB, ${time:-?}s | Receiver: ${rcomm:-?} MB, ${rtime:-?}s | Matches: ${matches:-?}"
    echo ""
}

echo "m,n,d,delta,L,sender_comm_MB,sender_time_s,receiver_comm_MB,receiver_time_s,matches" > "$LOG_DIR/results.csv"

# Configuration 1: baseline d=128, delta=4, varying m=n
run_experiment 256 256 128 4 32
run_experiment 1024 1024 128 4 32
run_experiment 4096 4096 128 4 32

# Configuration 2: d=128, delta=8
run_experiment 1024 1024 128 8 48

# Configuration 3: d=256, delta=4
run_experiment 1024 1024 256 4 24

# Configuration 4: d=256, delta=8
run_experiment 1024 1024 256 8 36

# Configuration 5: sensitivity on L (d=128, delta=4, m=n=1024)
run_experiment 1024 1024 128 4 16
run_experiment 1024 1024 128 4 24
run_experiment 1024 1024 128 4 48
run_experiment 1024 1024 128 4 64

# Configuration 6: unbalanced
run_experiment 256 4096 128 4 32
run_experiment 4096 256 128 4 32

echo "All experiments completed. Results in $LOG_DIR/results.csv"
cat "$LOG_DIR/results.csv"
