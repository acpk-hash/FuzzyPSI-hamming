#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/full_sweep}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$BUILD_DIR/fpsi_receiver" || ! -x "$BUILD_DIR/fpsi_sender" ]]; then
    bash "$ROOT_DIR/scripts/build_release.sh"
fi

BASE_PORT=25000
RESULTS="$LOG_DIR/results.csv"
echo "d,delta,L,m,n,comm_MB,time_s" > "$RESULTS"

run_one() {
    local m=$1 n=$2 d=$3 delta=$4 L=$5
    local port=$((BASE_PORT + RANDOM % 2000))
    local rlog="$LOG_DIR/r_d${d}_delta${delta}_m${m}_n${n}.log"
    local slog="$LOG_DIR/s_d${d}_delta${delta}_m${m}_n${n}.log"

    "$BUILD_DIR/fpsi_receiver" "$port" "$n" "$d" "$delta" "$L" > "$rlog" 2>&1 &
    local rpid=$!
    sleep 1
    "$BUILD_DIR/fpsi_sender" 127.0.0.1 "$port" "$m" "$d" "$delta" "$L" > "$slog" 2>&1
    wait "$rpid" || true

    local comm=$(grep "Total:" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?= MB)' || echo "ERR")
    local time=$(grep "Total:" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?=s,)' || echo "ERR")

    echo "$d,$delta,$L,$m,$n,$comm,$time" >> "$RESULTS"
    printf "  d=%-3s δ=%-2s L=%-2s m=%-4s n=%-4s | %8s MB | %8s s\n" "$d" "$delta" "$L" "$m" "$n" "$comm" "$time"
}

echo "============================================"
echo "  Full Parameter Sweep"
echo "============================================"
echo ""

# d=128
for delta in 4 8 16; do
    case $delta in
        4)  L=32 ;;
        8)  L=48 ;;
        16) L=64 ;;
    esac
    for size in 256 1024; do
        run_one $size $size 128 $delta $L
    done
    if [ $delta -le 8 ]; then
        run_one 4096 4096 128 $delta $L
    fi
done

# d=256
for delta in 4 8 16; do
    case $delta in
        4)  L=24 ;;
        8)  L=36 ;;
        16) L=48 ;;
    esac
    for size in 256 1024; do
        run_one $size $size 256 $delta $L
    done
    if [ $delta -le 8 ]; then
        run_one 4096 4096 256 $delta $L
    fi
done

# d=512
for delta in 4 8 16; do
    case $delta in
        4)  L=20 ;;
        8)  L=28 ;;
        16) L=40 ;;
    esac
    for size in 256 1024; do
        run_one $size $size 512 $delta $L
    done
done

echo ""
echo "============================================"
echo "  Sweep Complete"
echo "============================================"
echo ""
cat "$RESULTS"
