#!/usr/bin/env bash
set -euo pipefail

# Phase 2: Run Gao et al. baseline on feasible parameter points
# d=128: delta in {2, 4, 6} only (delta>=8 violates side_length constraint)
# d=256: delta in {2, 4, 6, 8, 10, 12, 14} (delta>=16 violates constraint)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAO_BUILD="${GAO_ROOT:-$ROOT_DIR/baselines/gao/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/delta_sweep_full}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$GAO_BUILD/main" ]]; then
    echo "[run_phase2_gao] Gao baseline executable not found at $GAO_BUILD/main" >&2
    exit 1
fi

GAO_RESULTS="$LOG_DIR/gao_results.csv"
echo "d,delta,m,n,comm_MB,online_time_s,offline_time_s,status" > "$GAO_RESULTS"

run_gao() {
    local m=$1 n=$2 d=$3 delta=$4
    local tag="d${d}_delta${delta}_m${m}_n${n}"
    local log="$LOG_DIR/gao_${tag}.log"

    local log_m=$(python3 -c "import math; print(int(math.log2($m)))")
    local log_n=$(python3 -c "import math; print(int(math.log2($n)))")

    # Timeout based on size: 256->600s, 1024->1200s, 4096->2400s
    local timeout_s=2400
    if (( m <= 256 && n <= 256 )); then timeout_s=600; fi
    if (( m <= 1024 && n <= 1024 )); then timeout_s=1200; fi

    printf "  [GAO] d=%-3s δ=%-2s m=%-4s n=%-4s | running (timeout %ds)..." "$d" "$delta" "$m" "$n" "$timeout_s"

    if ! timeout "${timeout_s}s" "$GAO_BUILD/main" -fpsi -t13 \
        -hams "$log_m" -hamr "$log_n" -hamdelta "$delta" -hamd "$d" -hami 6 > "$log" 2>&1; then
        echo "$d,$delta,$m,$n,TIMEOUT,TIMEOUT,TIMEOUT,TIMEOUT" >> "$GAO_RESULTS"
        printf " TIMEOUT\n"
        return
    fi

    # Check for constraint violation in output
    if grep -q "should be greater\|should not be\|should be less" "$log" 2>/dev/null; then
        echo "$d,$delta,$m,$n,---,---,---,CONSTRAINT" >> "$GAO_RESULTS"
        printf " CONSTRAINT VIOLATION\n"
        return
    fi

    local comm=$(grep "comm total:" "$log" 2>/dev/null | grep -oP '[0-9.]+(?=MB)' || echo "ERR")
    # Timer format: "online done       93499.3   2151.798  *******"
    # Fields: $1=online/Offline $2=done $3=cumulative_ms $4=diff_ms
    local online_diff_ms=$(grep "online done" "$log" 2>/dev/null | awk '{print $4}' || echo "ERR")
    local offline_diff_ms=$(grep "Offline done" "$log" 2>/dev/null | awk '{print $4}' || echo "ERR")

    local online_s="ERR"
    local offline_s="ERR"
    if [[ "$online_diff_ms" != "ERR" && -n "$online_diff_ms" ]]; then
        online_s=$(python3 -c "print(round($online_diff_ms/1000, 3))" 2>/dev/null || echo "ERR")
    fi
    if [[ "$offline_diff_ms" != "ERR" && -n "$offline_diff_ms" ]]; then
        offline_s=$(python3 -c "print(round($offline_diff_ms/1000, 3))" 2>/dev/null || echo "ERR")
    fi

    echo "$d,$delta,$m,$n,$comm,$online_s,$offline_s,OK" >> "$GAO_RESULTS"
    printf " %s MB | %ss (online) | %ss (offline)\n" "$comm" "$online_s" "$offline_s"
}

echo "============================================"
echo "  Phase 2: Gao et al. Baseline"
echo "  Started: $(date)"
echo "============================================"
echo ""

# d=128: only delta=2,4,6 are feasible
echo "--- d=128 (feasible: delta=2,4,6) ---"
for delta in 2 4 6; do
    for size in 256 1024 4096; do
        run_gao "$size" "$size" 128 "$delta"
    done
done

# Record infeasible points
for delta in 8 10 12 14 16 20 24 32; do
    for size in 256 1024 4096; do
        echo "128,$delta,$size,$size,---,---,---,CONSTRAINT" >> "$GAO_RESULTS"
    done
done

echo ""
echo "--- d=256 (feasible: delta=2,4,6,8,10,12,14) ---"
for delta in 2 4 6 8 10 12 14; do
    for size in 256 1024 4096; do
        run_gao "$size" "$size" 256 "$delta"
    done
done

# Record infeasible points for d=256
for delta in 16 20 24 32; do
    for size in 256 1024 4096; do
        echo "256,$delta,$size,$size,---,---,---,CONSTRAINT" >> "$GAO_RESULTS"
    done
done

echo ""
echo "=== Phase 2 Complete: $(date) ==="
echo ""
echo "Results saved to: $GAO_RESULTS"
cat "$GAO_RESULTS"
