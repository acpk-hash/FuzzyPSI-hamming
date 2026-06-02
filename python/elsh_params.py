#!/usr/bin/env python3
"""Compute E-LSH parameter recommendations from exact parity-collision probability."""

import argparse
import math


def collision_probability(d: int, delta: int, k: int) -> float:
    denom = math.comb(d, k)
    total = 0.0
    for r in range(0, min(k, delta) + 1, 2):
        total += math.comb(delta, r) * math.comb(d - delta, k - r) / denom
    return total


def recommended_params(d: int, delta: int, lam: int) -> tuple[int, float, int]:
    k = math.ceil(d / (delta + 1))
    p_delta = collision_probability(d, delta, k)
    l_min = math.ceil(lam / (-math.log2(1.0 - p_delta)))
    return k, p_delta, l_min


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--lambda", dest="lam", type=int, default=40)
    parser.add_argument("--d", type=int, nargs="*", default=[128, 256, 512])
    parser.add_argument("--delta", type=int, nargs="*", default=[2, 4, 6, 8, 10, 12, 16, 24, 32])
    args = parser.parse_args()

    print("d,delta,k,p_delta,L_min,miss_prob")
    for d in args.d:
        for delta in args.delta:
            if delta >= d:
                continue
            k, p_delta, l_min = recommended_params(d, delta, args.lam)
            miss_prob = (1.0 - p_delta) ** l_min
            print(f"{d},{delta},{k},{p_delta:.10f},{l_min},{miss_prob:.6e}")


if __name__ == "__main__":
    main()
