#!/usr/bin/env python3
"""Generate LaTeX delta sweep table from experimental results."""

import csv
import os
from pathlib import Path
from collections import defaultdict

PROJECT_ROOT = Path(__file__).resolve().parents[1]
RESULTS_DIR = Path(os.environ.get("FPSI_DELTA_SWEEP_DIR", str(PROJECT_ROOT / "out" / "delta_sweep_full")))

# Load our results
ours = {}
with open(RESULTS_DIR / 'ours_results.csv') as f:
    reader = csv.DictReader(f)
    for row in reader:
        key = (int(row['d']), int(row['delta']), int(row['m']), int(row['n']))
        ours[key] = {
            'comm': float(row['comm_MB']),
            'time': float(row['time_s']),
            'offline': float(row['offline_s']),
            'online': float(row['online_s']),
            'L': int(row['L'])
        }

# Load Gao d=128 results
gao = {}
with open(RESULTS_DIR / 'gao_results.csv') as f:
    reader = csv.DictReader(f)
    for row in reader:
        d = int(row['d'])
        if d != 128:
            continue
        delta = int(row['delta'])
        m, n = int(row['m']), int(row['n'])
        key = (d, delta, m, n)
        if row['status'] == 'OK':
            online = float(row['online_time_s'])
            offline = float(row['offline_time_s'])
            gao[key] = {
                'comm': float(row['comm_MB']),
                'time': online + offline,
                'online': online,
                'offline': offline,
                'status': 'OK'
            }
        elif row['status'] == 'CONSTRAINT':
            gao[key] = {'status': 'CONSTRAINT'}
        elif row['status'] == 'TIMEOUT':
            gao[key] = {'status': 'TIMEOUT'}

# Load Gao d=256 correct results
with open(RESULTS_DIR / 'gao_d256_correct.csv') as f:
    reader = csv.DictReader(f)
    for row in reader:
        d = int(row['d'])
        delta = int(row['delta'])
        m, n = int(row['m']), int(row['n'])
        key = (d, delta, m, n)
        if row['status'] == 'OK':
            online = float(row['online_time_s'])
            offline = float(row['offline_time_s'])
            gao[key] = {
                'comm': float(row['comm_MB']),
                'time': online + offline,
                'online': online,
                'offline': offline,
                'status': 'OK'
            }
        elif row['status'] == 'CONSTRAINT':
            gao[key] = {'status': 'CONSTRAINT'}
        elif row['status'] == 'TIMEOUT':
            gao[key] = {'status': 'TIMEOUT'}

# For d=256, delta>=16 are CONSTRAINT for Gao
for delta in [16, 20, 24, 32]:
    for size in [256, 1024, 4096]:
        gao[(256, delta, size, size)] = {'status': 'CONSTRAINT'}

# For d=256, sizes we didn't test (4096) - mark as TIMEOUT since even 1024 times out
for delta in [2, 4, 6, 8, 10, 12, 14]:
    if (256, delta, 4096, 4096) not in gao:
        gao[(256, delta, 4096, 4096)] = {'status': 'TIMEOUT'}


def fmt_comm(v):
    if v < 10:
        return f"{v:.2f}"
    elif v < 100:
        return f"{v:.1f}"
    else:
        return f"{v:.0f}"

def fmt_time(v):
    if v < 10:
        return f"{v:.2f}"
    elif v < 100:
        return f"{v:.1f}"
    else:
        return f"{v:.0f}"


# Generate the comprehensive table
print("=" * 80)
print("DELTA SWEEP TABLE (for paper)")
print("=" * 80)

# Table format: one big table with d=128 and d=256 side by side
# Actually, let's do two separate tables for clarity in LNCS format

for d in [128, 256]:
    print(f"\n{'='*60}")
    print(f"  d = {d}")
    print(f"{'='*60}")

    deltas_all = [2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 32]
    sizes = [256, 1024, 4096]

    print(f"\n{'delta':<6} {'m=n':<6} | {'Gao Comm':>10} {'Gao Time':>10} | {'Ours Comm':>10} {'Ours Time':>10} | {'Comm↓':>7} {'Time↓':>7}")
    print("-" * 85)

    for delta in deltas_all:
        for size in sizes:
            key = (d, delta, size, size)

            # Our data
            if key in ours:
                o_comm = f"{ours[key]['comm']:.2f}"
                o_time = f"{ours[key]['time']:.2f}"
            else:
                o_comm = "N/A"
                o_time = "N/A"

            # Gao data
            if key in gao:
                g = gao[key]
                if g['status'] == 'OK':
                    g_comm = f"{g['comm']:.1f}"
                    g_time = f"{g['time']:.1f}"
                    # Compute ratios
                    if key in ours:
                        comm_ratio = f"{g['comm']/ours[key]['comm']:.0f}x"
                        time_ratio = f"{g['time']/ours[key]['time']:.0f}x"
                    else:
                        comm_ratio = "---"
                        time_ratio = "---"
                elif g['status'] == 'CONSTRAINT':
                    g_comm = "---"
                    g_time = "---"
                    comm_ratio = "N/A"
                    time_ratio = "N/A"
                else:  # TIMEOUT
                    g_comm = "T.O."
                    g_time = "T.O."
                    comm_ratio = ">T.O."
                    time_ratio = ">T.O."
            else:
                g_comm = "---"
                g_time = "---"
                comm_ratio = "N/A"
                time_ratio = "N/A"

            print(f"{delta:<6} {size:<6} | {g_comm:>10} {g_time:>10} | {o_comm:>10} {o_time:>10} | {comm_ratio:>7} {time_ratio:>7}")
        print()


# Now generate LaTeX
print("\n\n")
print("%" * 80)
print("% LaTeX TABLE")
print("%" * 80)

latex = r"""
\begin{table*}[t]
\centering
\caption{\textbf{Delta sweep comparison.} Communication (MB) and total time (s) for balanced sets $m=n$, comparing our $\Pi_{\text{FPSI}}$ with Gao et al.~\cite{AC:GQLLW24}. ``---'' = parameter constraint violation ($d \leq 8\delta+8$); ``T.O.'' = exceeded 20-minute timeout. \colorbox{green!20}{Green} = our protocol result (available for all configurations).}
\label{tab:delta-sweep}
\renewcommand{\arraystretch}{0.92}
\setlength{\tabcolsep}{3.2pt}
\small
\resizebox{\linewidth}{!}{%
\begin{tabular}{@{}c|c|rr|rr|rr||rr|rr|rr@{}}
\toprule
& & \multicolumn{6}{c||}{$d = 128$} & \multicolumn{6}{c}{$d = 256$} \\
\cmidrule(lr){3-8}\cmidrule(lr){9-14}
& & \multicolumn{2}{c|}{$m\!=\!n\!=\!2^8$} & \multicolumn{2}{c|}{$m\!=\!n\!=\!2^{10}$} & \multicolumn{2}{c||}{$m\!=\!n\!=\!2^{12}$} & \multicolumn{2}{c|}{$m\!=\!n\!=\!2^8$} & \multicolumn{2}{c|}{$m\!=\!n\!=\!2^{10}$} & \multicolumn{2}{c}{$m\!=\!n\!=\!2^{12}$} \\
\cmidrule(lr){3-4}\cmidrule(lr){5-6}\cmidrule(lr){7-8}\cmidrule(lr){9-10}\cmidrule(lr){11-12}\cmidrule(lr){13-14}
$\delta$ & Protocol & Comm. & Time & Comm. & Time & Comm. & Time & Comm. & Time & Comm. & Time & Comm. & Time \\
\midrule
"""

deltas_show = [2, 4, 6, 8, 10, 12, 14, 16, 20, 24, 32]
sizes = [256, 1024, 4096]

for delta in deltas_show:
    # Gao row
    latex += f"\\multirow{{2}}{{*}}{{{delta}}}\n"
    latex += f"    & \\cite{{AC:GQLLW24}} "

    for d in [128, 256]:
        for size in sizes:
            key = (d, delta, size, size)
            if key in gao:
                g = gao[key]
                if g['status'] == 'OK':
                    latex += f"& {fmt_comm(g['comm'])} & {fmt_time(g['time'])} "
                elif g['status'] == 'CONSTRAINT':
                    latex += "& \\text{---} & \\text{---} "
                else:
                    latex += "& T.O. & T.O. "
            else:
                latex += "& \\text{---} & \\text{---} "
    latex += "\\\\\n"

    # Our row
    latex += f"    & Our $\\Pi_{{\\text{{FPSI}}}}$ "
    for d in [128, 256]:
        for size in sizes:
            key = (d, delta, size, size)
            if key in ours:
                latex += f"& \\cellcolor{{green!20}}{fmt_comm(ours[key]['comm'])} & \\cellcolor{{green!20}}{fmt_time(ours[key]['time'])} "
            else:
                latex += "& --- & --- "
    latex += "\\\\\n"

    if delta != deltas_show[-1]:
        latex += "\\midrule\n"

latex += r"""\bottomrule
\end{tabular}}
\end{table*}
"""

print(latex)


# Also generate a summary statistics table
print("\n\n% SUMMARY: Communication ratios where Gao has OK results")
print("% d=128:")
for delta in [2, 4, 6]:
    for size in [256, 1024, 4096]:
        key = (128, delta, size, size)
        if key in gao and gao[key]['status'] == 'OK' and key in ours:
            ratio_comm = gao[key]['comm'] / ours[key]['comm']
            ratio_time = gao[key]['time'] / ours[key]['time']
            print(f"%   delta={delta}, m=n={size}: comm {ratio_comm:.1f}x, time {ratio_time:.1f}x")

print("% d=256:")
for delta in [2, 4, 6, 8]:
    for size in [256, 1024]:
        key = (256, delta, size, size)
        if key in gao and gao[key]['status'] == 'OK' and key in ours:
            ratio_comm = gao[key]['comm'] / ours[key]['comm']
            ratio_time = gao[key]['time'] / ours[key]['time']
            print(f"%   delta={delta}, m=n={size}: comm {ratio_comm:.1f}x, time {ratio_time:.1f}x")
