#!/usr/bin/env bash
set -euo pipefail

# Phase 1 only: Run OUR protocol across all delta/d/size combinations
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OURS_BUILD="${BUILD_DIR:-$ROOT_DIR/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/delta_sweep_full}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$OURS_BUILD/fpsi_receiver" || ! -x "$OURS_BUILD/fpsi_sender" ]]; then
    bash "$ROOT_DIR/scripts/build_release.sh"
fi

BASE_PORT=27000
OURS_RESULTS="$LOG_DIR/ours_results.csv"
echo "d,delta,m,n,L,comm_MB,time_s,offline_s,online_s" > "$OURS_RESULTS"

get_L() {
    local d=$1 delta=$2
    python3 "$ROOT_DIR/scripts/elsh_params.py" --lambda 40 --d "$d" --delta "$delta" | \
        awk -F, -v d="$d" -v delta="$delta" 'NR>1 && $1==d && $2==delta {print $5}'
}

run_ours() {
    local m=$1 n=$2 d=$3 delta=$4 L=$5
    local port=$((BASE_PORT + RANDOM % 3000))
    local tag="d${d}_delta${delta}_m${m}_n${n}_L${L}"
    local rlog="$LOG_DIR/ours_recv_${tag}.log"
    local slog="$LOG_DIR/ours_send_${tag}.log"

    "$OURS_BUILD/fpsi_receiver" "$port" "$n" "$d" "$delta" "$L" > "$rlog" 2>&1 &
    local rpid=$!
    sleep 1

    if ! "$OURS_BUILD/fpsi_sender" 127.0.0.1 "$port" "$m" "$d" "$delta" "$L" > "$slog" 2>&1; then
        kill "$rpid" 2>/dev/null || true
        wait "$rpid" 2>/dev/null || true
        echo "$d,$delta,$m,$n,$L,ERR,ERR,ERR,ERR" >> "$OURS_RESULTS"
        printf "  [OURS] d=%-3s δ=%-2s m=%-4s n=%-4s L=%-2s | ERROR\n" "$d" "$delta" "$m" "$n" "$L"
        return
    fi
    wait "$rpid" 2>/dev/null || true

    # Parse receiver log
    local offline=$(grep "offline done" "$rlog" 2>/dev/null | grep -oP '[\d.]+(?=s,)' | head -1 || echo "ERR")
    local online=$(grep "online done" "$rlog" 2>/dev/null | grep -oP '[\d.]+(?=s,)' | head -1 || echo "ERR")
    local comm=$(grep "^Total:" "$rlog" 2>/dev/null | grep -oP '[\d.]+(?= MB)' || \
                 grep "Total:.*MB" "$rlog" 2>/dev/null | grep -oP '[\d.]+(?= MB)' | tail -1 || echo "ERR")

    local total_time="ERR"
    if [[ "$offline" != "ERR" && "$online" != "ERR" ]]; then
        total_time=$(python3 -c "print(round($offline + $online, 4))")
    fi

    echo "$d,$delta,$m,$n,$L,$comm,$total_time,$offline,$online" >> "$OURS_RESULTS"
    printf "  [OURS] d=%-3s δ=%-2s m=%-4s n=%-4s L=%-2s | %8s MB | %8s s\n" "$d" "$delta" "$m" "$n" "$L" "$comm" "$total_time"
}

echo "============================================"
echo "  Phase 1: OUR Protocol Delta Sweep"
echo "  Started: $(date)"
echo "============================================"
echo ""

for d in 128 256; do
    echo "--- d=$d ---"
    for delta in 2 4 6 8 10 12 14 16 20 24 32; do
        L=$(get_L "$d" "$delta")
        if [[ -z "$L" ]]; then
            echo "  SKIP: no L for d=$d delta=$delta"
            continue
        fi
        for size in 256 1024 4096; do
            run_ours "$size" "$size" "$d" "$delta" "$L"
        done
    done
done

echo ""
echo "=== Phase 1 Complete: $(date) ==="
echo ""
echo "Results saved to: $OURS_RESULTS"
cat "$OURS_RESULTS"
