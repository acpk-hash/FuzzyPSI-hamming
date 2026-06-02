#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Full Delta Sweep: Ours vs Gao et al.
# Covers: d=128 (delta=2..32), d=256 (delta=2..32)
# Scales: m=n in {256, 1024, 4096}
# =============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OURS_BUILD="${BUILD_DIR:-$ROOT_DIR/build}"
GAO_BUILD="${GAO_ROOT:-$ROOT_DIR/baselines/gao/build}"

LOG_DIR="${OUT_DIR:-$ROOT_DIR/out/delta_sweep_full}"
mkdir -p "$LOG_DIR"

if [[ ! -x "$OURS_BUILD/fpsi_receiver" || ! -x "$OURS_BUILD/fpsi_sender" ]]; then
    bash "$ROOT_DIR/scripts/build_release.sh"
fi

if [[ ! -x "$GAO_BUILD/main" ]]; then
    echo "[run_delta_sweep_full] Gao baseline executable not found at $GAO_BUILD/main" >&2
    echo "[run_delta_sweep_full] build baselines/gao first or set GAO_ROOT to an existing Gao build directory" >&2
    exit 1
fi

BASE_PORT=27000
OURS_RESULTS="$LOG_DIR/ours_results.csv"
GAO_RESULTS="$LOG_DIR/gao_results.csv"
COMBINED="$LOG_DIR/combined_results.csv"

echo "d,delta,m,n,L,comm_MB,time_s,offline_s,online_s" > "$OURS_RESULTS"
echo "d,delta,m,n,comm_MB,time_s,offline_s,online_s,status" > "$GAO_RESULTS"

# E-LSH parameter lookup
get_L() {
    local d=$1 delta=$2
    python3 "$ROOT_DIR/scripts/elsh_params.py" --lambda 40 --d "$d" --delta "$delta" | \
        awk -F, -v d="$d" -v delta="$delta" 'NR>1 && $1==d && $2==delta {print $5}'
}

# Run our protocol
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

    local comm=$(grep "^Total:" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?= MB)' || \
                 grep "Total:.*MB" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?= MB)' || echo "ERR")
    local offline=$(grep "offline done" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?=s,)' || echo "ERR")
    local online=$(grep "online done" "$rlog" 2>/dev/null | grep -oP '[0-9.]+(?=s,)' || echo "ERR")
    local total_time="ERR"
    if [[ "$offline" != "ERR" && "$online" != "ERR" ]]; then
        total_time=$(echo "$offline + $online" | bc)
    fi

    echo "$d,$delta,$m,$n,$L,$comm,$total_time,$offline,$online" >> "$OURS_RESULTS"
    printf "  [OURS] d=%-3s δ=%-2s m=%-4s n=%-4s L=%-2s | %8s MB | %8s s\n" "$d" "$delta" "$m" "$n" "$L" "$comm" "$total_time"
}

# Run Gao et al. baseline
run_gao() {
    local m=$1 n=$2 d=$3 delta=$4
    local tag="d${d}_delta${delta}_m${m}_n${n}"
    local log="$LOG_DIR/gao_${tag}.log"

    # Check Gao constraint: d > 8*delta + 8
    local min_d=$((8 * delta + 8))
    if (( d <= min_d )); then
        echo "$d,$delta,$m,$n,---,---,---,---,CONSTRAINT" >> "$GAO_RESULTS"
        printf "  [GAO]  d=%-3s δ=%-2s m=%-4s n=%-4s | --- (d <= 8δ+8=%d)\n" "$d" "$delta" "$m" "$n" "$min_d"
        return
    fi

    # Compute log2 of m and n
    local log_m=$(python3 -c "import math; print(int(math.log2($m)))")
    local log_n=$(python3 -c "import math; print(int(math.log2($n)))")

    # Timeout: scale with set size. m=n=256 takes ~3min, 1024 takes ~10min, 4096 takes ~40min
    local timeout_s=1800
    if (( m <= 256 && n <= 256 )); then timeout_s=600; fi
    if (( m <= 1024 && n <= 1024 )); then timeout_s=1200; fi

    printf "  [GAO]  d=%-3s δ=%-2s m=%-4s n=%-4s | running (timeout %ds)...\n" "$d" "$delta" "$m" "$n" "$timeout_s"

    if ! timeout "${timeout_s}s" "$GAO_BUILD/main" -fpsi -t13 \
        -hams "$log_m" -hamr "$log_n" -hamdelta "$delta" -hami 6 -file > "$log" 2>&1; then
        echo "$d,$delta,$m,$n,TIMEOUT,TIMEOUT,TIMEOUT,TIMEOUT,TIMEOUT" >> "$GAO_RESULTS"
        printf "  [GAO]  d=%-3s δ=%-2s m=%-4s n=%-4s | TIMEOUT\n" "$d" "$delta" "$m" "$n"
        return
    fi

    # Parse Gao output format:
    # "comm total:  91.900MB"
    # "Offline done      152391.9  152391.949  **********"  (col2=cumulative_ms, col3=diff_ms)
    # "online done       156141.0   3749.078  *******"      (col2=cumulative_ms, col3=diff_ms)
    local comm=$(grep "comm total:" "$log" 2>/dev/null | grep -oP '[0-9.]+(?=MB)' || echo "ERR")

    # diff_ms for online done = actual online time in ms
    local online_diff_ms=$(grep "online done" "$log" 2>/dev/null | awk '{print $3}' || echo "ERR")
    # diff_ms for Offline done = actual offline time in ms
    local offline_diff_ms=$(grep "Offline done" "$log" 2>/dev/null | awk '{print $3}' || echo "ERR")

    local online_time_s="ERR"
    local offline_time_s="ERR"
    if [[ "$online_diff_ms" != "ERR" && -n "$online_diff_ms" ]]; then
        online_time_s=$(python3 -c "print(round($online_diff_ms/1000, 3))" 2>/dev/null || echo "ERR")
    fi
    if [[ "$offline_diff_ms" != "ERR" && -n "$offline_diff_ms" ]]; then
        offline_time_s=$(python3 -c "print(round($offline_diff_ms/1000, 3))" 2>/dev/null || echo "ERR")
    fi

    echo "$d,$delta,$m,$n,$comm,$online_time_s,$offline_time_s,$online_time_s,OK" >> "$GAO_RESULTS"
    printf "  [GAO]  d=%-3s δ=%-2s m=%-4s n=%-4s | %8s MB | %8s s (online)\n" "$d" "$delta" "$m" "$n" "$comm" "$online_time_s"
}

echo "============================================"
echo "  Full Delta Sweep Experiment"
echo "  Started: $(date)"
echo "============================================"
echo ""

# =============================================
# Phase 1: Our protocol (fast, ~2-50s per point)
# =============================================
echo "=== Phase 1: Running OUR protocol ==="
echo ""

for d in 128 256; do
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
echo "=== Phase 1 Complete ==="
echo ""

# =============================================
# Phase 2: Gao baseline (slow, ~3-40min per point)
# =============================================
echo "=== Phase 2: Running GAO baseline ==="
echo ""

for d in 128 256; do
    for delta in 2 4 6 8 10 12 14 16 20 24 32; do
        for size in 256 1024 4096; do
            run_gao "$size" "$size" "$d" "$delta"
        done
    done
done

echo ""
echo "=== Phase 2 Complete ==="
echo ""

# =============================================
# Combine results
# =============================================
echo "d,delta,m,n,ours_L,ours_comm_MB,ours_time_s,gao_comm_MB,gao_time_s,gao_status,comm_ratio,time_ratio" > "$COMBINED"

python3 - "$OURS_RESULTS" "$GAO_RESULTS" "$COMBINED" << 'PYEOF'
import csv, sys

ours_file, gao_file, out_file = sys.argv[1], sys.argv[2], sys.argv[3]

ours = {}
with open(ours_file) as f:
    for row in csv.DictReader(f):
        key = (row['d'], row['delta'], row['m'], row['n'])
        ours[key] = row

gao = {}
with open(gao_file) as f:
    for row in csv.DictReader(f):
        key = (row['d'], row['delta'], row['m'], row['n'])
        gao[key] = row

with open(out_file, 'w') as f:
    w = csv.writer(f)
    w.writerow(['d','delta','m','n','ours_L','ours_comm_MB','ours_time_s','gao_comm_MB','gao_time_s','gao_status','comm_ratio','time_ratio'])
    for key in sorted(set(list(ours.keys()) + list(gao.keys()))):
        o = ours.get(key, {})
        g = gao.get(key, {})
        ours_comm = o.get('comm_MB', 'N/A')
        ours_time = o.get('time_s', 'N/A')
        ours_L = o.get('L', 'N/A')
        gao_comm = g.get('comm_MB', '---')
        gao_time = g.get('time_s', '---')
        gao_status = g.get('status', 'N/A')

        comm_ratio = '---'
        time_ratio = '---'
        try:
            if gao_comm not in ('---', 'TIMEOUT', 'ERR', 'N/A') and ours_comm not in ('ERR', 'N/A'):
                comm_ratio = f"{float(gao_comm)/float(ours_comm):.1f}x"
        except: pass
        try:
            if gao_time not in ('---', 'TIMEOUT', 'ERR', 'N/A') and ours_time not in ('ERR', 'N/A'):
                time_ratio = f"{float(gao_time)/float(ours_time):.1f}x"
        except: pass

        w.writerow([key[0], key[1], key[2], key[3], ours_L, ours_comm, ours_time, gao_comm, gao_time, gao_status, comm_ratio, time_ratio])

print(f"Combined results written to {out_file}")
PYEOF

echo ""
echo "============================================"
echo "  All Done: $(date)"
echo "============================================"
echo ""
echo "Results:"
echo "  Ours:     $OURS_RESULTS"
echo "  Gao:      $GAO_RESULTS"
echo "  Combined: $COMBINED"
echo ""
cat "$COMBINED"
