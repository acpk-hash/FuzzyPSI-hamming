#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
BASELINE_DIR="${GAO_ROOT:-$ROOT_DIR/baselines/gao/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/comparison}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$BUILD_DIR/fpsi_receiver" || ! -x "$BUILD_DIR/fpsi_sender" ]]; then
    bash "$ROOT_DIR/scripts/build_release.sh"
fi

if [[ ! -x "$BASELINE_DIR/main" ]]; then
    echo "[run_comparison] Gao baseline executable not found at $BASELINE_DIR/main" >&2
    echo "[run_comparison] build baselines/gao first or set GAO_ROOT to an existing Gao build directory" >&2
    exit 1
fi

BASE_PORT=24200

echo "============================================================"
echo "  FPSI Protocol Comparison"
echo "  Ours (E-LSH + HE) vs Gao et al. (ASIACRYPT 2024)"
echo "============================================================"
echo ""
echo "Hardware: $(grep 'model name' /proc/cpuinfo | head -1 | cut -d: -f2 | xargs)"
echo "Date: $(date)"
echo ""

RESULTS="$LOG_DIR/comparison_results.csv"
echo "setting,protocol,comm_MB,online_time_s" > "$RESULTS"

run_ours() {
    local m=$1 n=$2 d=$3 delta=$4 L=$5
    local port=$((BASE_PORT + RANDOM % 1000))
    local tag="ours_m${m}_n${n}_d${d}_delta${delta}"
    local rlog="$LOG_DIR/${tag}_recv.log"
    local slog="$LOG_DIR/${tag}_send.log"

    "$BUILD_DIR/fpsi_receiver" "$port" "$n" "$d" "$delta" "$L" > "$rlog" 2>&1 &
    local rpid=$!
    sleep 1
    "$BUILD_DIR/fpsi_sender" 127.0.0.1 "$port" "$m" "$d" "$delta" "$L" > "$slog" 2>&1
    wait "$rpid" || true

    # Parse: "Total:   Xs, Y MB"
    local total_line_s=$(grep "Total:" "$slog" | head -1)
    local total_line_r=$(grep "Total:" "$rlog" | head -1)

    local comm=$(echo "$total_line_r" | grep -oP '[0-9.]+(?= MB)')
    local time=$(echo "$total_line_r" | grep -oP '[0-9.]+(?=s,)')

    echo "${comm:-0} ${time:-0}"
}

run_baseline() {
    local m_log=$1 n_log=$2 delta=$3
    local tag="baseline_m2e${m_log}_n2e${n_log}_delta${delta}"

    cd "$BASELINE_DIR"
    local output
    output=$(./main -fpsi -t13 -hamdelta "$delta" -hams "$m_log" -hamr "$n_log" -hami 6 2>&1)
    cd "$ROOT_DIR"

    echo "$output" > "$LOG_DIR/${tag}.log"

    # Parse: "[fpsi_hamming] comm total:  91.899MB"
    local comm=$(echo "$output" | grep "comm total" | grep -oP '[0-9.]+(?=MB)')
    # Parse: "online done       153513.3   3722.422"
    local online_ms=$(echo "$output" | grep "online done" | awk '{print $4}')
    local time_s=""
    if [ -n "$online_ms" ]; then
        time_s=$(echo "scale=3; $online_ms / 1000" | bc)
    fi

    echo "${comm:-0} ${time_s:-0}"
}

echo "================================================================"
echo "  Table VI: Balanced Comparison (d=128, delta=4)"
echo "================================================================"
echo ""
printf "%-8s | %-20s | %10s | %10s | %10s\n" "m=n" "Protocol" "Comm(MB)" "Time(s)" "Speedup"
printf "%-8s-+-%-20s-+-%10s-+-%10s-+-%10s\n" "--------" "--------------------" "----------" "----------" "----------"

for log_size in 8 10 12; do
    size=$((1 << log_size))
    delta=4
    L=32

    echo -n "  Running Gao et al. m=n=2^${log_size}..." >&2
    bl=$(run_baseline "$log_size" "$log_size" "$delta")
    bl_comm=$(echo "$bl" | awk '{print $1}')
    bl_time=$(echo "$bl" | awk '{print $2}')
    echo " done (${bl_comm} MB, ${bl_time}s)" >&2

    echo -n "  Running Ours m=n=2^${log_size}..." >&2
    ours=$(run_ours "$size" "$size" 128 "$delta" "$L")
    ours_comm=$(echo "$ours" | awk '{print $1}')
    ours_time=$(echo "$ours" | awk '{print $2}')
    echo " done (${ours_comm} MB, ${ours_time}s)" >&2

    # Compute speedups
    comm_ratio=""
    time_ratio=""
    if [ "$ours_comm" != "0" ] && [ "$bl_comm" != "0" ]; then
        comm_ratio=$(echo "scale=2; $bl_comm / $ours_comm" | bc 2>/dev/null || echo "N/A")
    fi
    if [ "$ours_time" != "0" ] && [ "$bl_time" != "0" ]; then
        time_ratio=$(echo "scale=2; $bl_time / $ours_time" | bc 2>/dev/null || echo "N/A")
    fi

    printf "%-8s | %-20s | %10s | %10s | %10s\n" "2^${log_size}" "Gao et al." "$bl_comm" "$bl_time" "-"
    printf "%-8s | %-20s | %10s | %10s | %10s\n" "" "Ours (HE-based)" "$ours_comm" "$ours_time" "${time_ratio}x"
    printf "%-8s | %-20s | %10s | %10s | %10s\n" "" "" "" "" "Comm: ${comm_ratio}x less"
    echo ""

    echo "balanced_2e${log_size},Gao_et_al,$bl_comm,$bl_time" >> "$RESULTS"
    echo "balanced_2e${log_size},Ours_HE,$ours_comm,$ours_time" >> "$RESULTS"
done

echo ""
echo "================================================================"
echo "  Table VII: Unbalanced Comparison (d=128, delta=4, m=2^8)"
echo "================================================================"
echo ""
printf "%-8s | %-20s | %10s | %10s\n" "n" "Protocol" "Comm(MB)" "Time(s)"
printf "%-8s-+-%-20s-+-%10s-+-%10s\n" "--------" "--------------------" "----------" "----------"

for n_log in 8 10 12; do
    n_size=$((1 << n_log))
    m_log=8
    delta=4
    L=32

    echo -n "  Running Gao et al. m=2^8, n=2^${n_log}..." >&2
    bl=$(run_baseline "$m_log" "$n_log" "$delta")
    bl_comm=$(echo "$bl" | awk '{print $1}')
    bl_time=$(echo "$bl" | awk '{print $2}')
    echo " done" >&2

    echo -n "  Running Ours m=256, n=$n_size..." >&2
    ours=$(run_ours 256 "$n_size" 128 "$delta" "$L")
    ours_comm=$(echo "$ours" | awk '{print $1}')
    ours_time=$(echo "$ours" | awk '{print $2}')
    echo " done" >&2

    printf "%-8s | %-20s | %10s | %10s\n" "2^${n_log}" "Gao et al." "$bl_comm" "$bl_time"
    printf "%-8s | %-20s | %10s | %10s\n" "" "Ours (HE-based)" "$ours_comm" "$ours_time"
    echo ""

    echo "unbalanced_m256_n2e${n_log},Gao_et_al,$bl_comm,$bl_time" >> "$RESULTS"
    echo "unbalanced_m256_n2e${n_log},Ours_HE,$ours_comm,$ours_time" >> "$RESULTS"
done

echo ""
echo "================================================================"
echo "  Results saved to: $RESULTS"
echo "================================================================"
cat "$RESULTS"
