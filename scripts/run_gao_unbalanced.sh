#!/usr/bin/env bash
set -euo pipefail

# Run Gao et al. for unbalanced settings: d=128, delta=4
# m,n in {256, 1024, 4096} (all 9 combinations)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAO_BUILD="${GAO_ROOT:-$ROOT_DIR/baselines/gao/build}"
LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/unbalanced_gao}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$GAO_BUILD/main" ]]; then
    echo "[run_gao_unbalanced] Gao baseline executable not found at $GAO_BUILD/main" >&2
    echo "[run_gao_unbalanced] build baselines/gao first or set GAO_ROOT to an existing Gao build directory" >&2
    exit 1
fi

RESULTS="$LOG_DIR/gao_unbalanced_results.csv"
echo "d,delta,m,n,comm_MB,online_time_s,offline_time_s,status" > "$RESULTS"

run_gao() {
    local m=$1 n=$2 d=$3 delta=$4
    local tag="d${d}_delta${delta}_m${m}_n${n}"
    local log="$LOG_DIR/gao_${tag}.log"

    local log_m=$(python3 -c "import math; print(int(math.log2($m)))")
    local log_n=$(python3 -c "import math; print(int(math.log2($n)))")

    # Timeout: 1200s for configs involving 4096, 600s otherwise
    local timeout_s=600
    if (( m >= 4096 || n >= 4096 )); then timeout_s=1200; fi

    printf "  [GAO] d=%-3s δ=%-2s m=%-4s n=%-4s | running (timeout %ds)..." "$d" "$delta" "$m" "$n" "$timeout_s"

    if ! timeout "${timeout_s}s" "$GAO_BUILD/main" -fpsi -t13 \
        -hams "$log_m" -hamr "$log_n" -hamdelta "$delta" -hamd "$d" -hami 6 > "$log" 2>&1; then
        echo "$d,$delta,$m,$n,TIMEOUT,TIMEOUT,TIMEOUT,TIMEOUT" >> "$RESULTS"
        printf " TIMEOUT\n"
        return
    fi

    if grep -q "should be greater\|should not be\|should be less" "$log" 2>/dev/null; then
        echo "$d,$delta,$m,$n,---,---,---,CONSTRAINT" >> "$RESULTS"
        printf " CONSTRAINT VIOLATION\n"
        return
    fi

    local comm=$(grep "comm total:" "$log" 2>/dev/null | grep -oP '[0-9.]+(?=MB)' || echo "ERR")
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

    echo "$d,$delta,$m,$n,$comm,$online_s,$offline_s,OK" >> "$RESULTS"
    printf " %s MB | %ss (online) | %ss (offline)\n" "$comm" "$online_s" "$offline_s"
}

echo "============================================"
echo "  Gao et al. Unbalanced Experiment"
echo "  d=128, delta=4, all (m,n) combinations"
echo "  Started: $(date)"
echo "============================================"
echo ""

# All 9 combinations of m,n in {256, 1024, 4096}
for m in 256 1024 4096; do
    for n in 256 1024 4096; do
        run_gao "$m" "$n" 128 4
    done
done

echo ""
echo "=== Experiment Complete: $(date) ==="
echo ""
echo "Results:"
cat "$RESULTS"
