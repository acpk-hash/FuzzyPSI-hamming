#!/usr/bin/env python3
"""
Generate binarized embedding datasets for FPSI experiments.
Simulates the structure of real binarized neural embeddings (like MNIST/CIFAR)
by creating clustered binary vectors where same-cluster pairs have small Hamming distance.
"""
import numpy as np
import os, struct
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = Path(os.environ.get("FPSI_OUTPUT_DIR", str(PROJECT_ROOT / "out" / "demo_data")))
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

def generate_clustered_binary_data(n, d, num_clusters=10, intra_noise=0.05, seed=42):
    """
    Generate binary vectors clustered around num_clusters centroids.
    Same-cluster vectors have small Hamming distance (~d*intra_noise*2).
    Different-cluster vectors have Hamming distance ~d/2.
    """
    rng = np.random.default_rng(seed)

    # Generate cluster centroids (random binary vectors)
    centroids = rng.integers(0, 2, size=(num_clusters, d)).astype(np.uint8)

    # Assign each vector to a cluster
    labels = rng.integers(0, num_clusters, size=n)

    # Generate vectors by flipping bits from centroid
    vectors = np.zeros((n, d), dtype=np.uint8)
    for i in range(n):
        base = centroids[labels[i]].copy()
        # Flip each bit with probability intra_noise
        flip_mask = rng.random(d) < intra_noise
        vectors[i] = base ^ flip_mask.astype(np.uint8)

    return vectors, labels

def save_binary_vectors(vectors, filepath):
    n, d = vectors.shape
    with open(filepath, 'wb') as f:
        f.write(struct.pack('II', n, d))
        f.write(vectors.tobytes())
    print(f"  Saved {n} vectors of dim {d} to {filepath}")

print("=== Generating Binarized Embedding Datasets ===")
print("(Simulating clustered binary codes from neural embeddings)")
print()

for d in [128, 256, 512]:
    print(f"--- Dimension d={d} ---")

    # Shared centroids (same embedding model for both parties)
    rng_shared = np.random.default_rng(42)
    num_clusters = 10
    centroids = rng_shared.integers(0, 2, size=(num_clusters, d)).astype(np.uint8)

    # Intra-cluster noise: controls same-cluster Hamming distance
    # For d=128: noise=0.03 -> ~7.7 bits flipped -> Hamming ~8
    # For d=256: noise=0.02 -> ~10 bits flipped -> Hamming ~10
    # For d=512: noise=0.015 -> ~15 bits flipped -> Hamming ~15
    intra_noise = 0.03 if d == 128 else (0.02 if d == 256 else 0.015)

    def gen_from_centroids(n, centroids, noise, seed):
        rng = np.random.default_rng(seed)
        labels = rng.integers(0, num_clusters, size=n)
        vectors = np.zeros((n, d), dtype=np.uint8)
        for i in range(n):
            base = centroids[labels[i]].copy()
            flip_mask = rng.random(d) < noise
            vectors[i] = base ^ flip_mask.astype(np.uint8)
        return vectors, labels

    sender_data, sender_labels = gen_from_centroids(1024, centroids, intra_noise, seed=100)
    receiver_data, receiver_labels = gen_from_centroids(1024, centroids, intra_noise, seed=200)

    # Compute Hamming distance statistics
    same_dists = []
    diff_dists = []
    rng = np.random.default_rng(42)
    for _ in range(5000):
        i = rng.integers(0, 1024)
        j = rng.integers(0, 1024)
        dist = np.sum(sender_data[i] != receiver_data[j])
        if sender_labels[i] == receiver_labels[j]:
            same_dists.append(dist)
        else:
            diff_dists.append(dist)

    same_dists = np.array(same_dists)
    diff_dists = np.array(diff_dists)

    print(f"  Same-cluster Hamming: mean={same_dists.mean():.1f}, std={same_dists.std():.1f}")
    print(f"  Diff-cluster Hamming: mean={diff_dists.mean():.1f}, std={diff_dists.std():.1f}")

    # Count matches at various thresholds
    for delta in [4, 8, 16, 32]:
        matches = 0
        for i in range(100):
            for j in range(100):
                if np.sum(sender_data[i] != receiver_data[j]) <= delta:
                    matches += 1
        est = matches * (1024/100)**2
        print(f"  Matches at δ={delta}: ~{int(est)} (sampled {matches}/10000)")

    save_binary_vectors(sender_data, os.path.join(OUTPUT_DIR, f'sender_d{d}.bin'))
    save_binary_vectors(receiver_data, os.path.join(OUTPUT_DIR, f'receiver_d{d}.bin'))

    # Save stats
    with open(os.path.join(OUTPUT_DIR, f'stats_d{d}.txt'), 'w') as f:
        f.write(f"dimension: {d}\n")
        f.write(f"num_clusters: 10\n")
        f.write(f"intra_noise: {intra_noise}\n")
        f.write(f"sender_size: 1024\n")
        f.write(f"receiver_size: 1024\n")
        f.write(f"same_cluster_hamming_mean: {same_dists.mean():.2f}\n")
        f.write(f"same_cluster_hamming_std: {same_dists.std():.2f}\n")
        f.write(f"diff_cluster_hamming_mean: {diff_dists.mean():.2f}\n")
        f.write(f"diff_cluster_hamming_std: {diff_dists.std():.2f}\n")

    print()

print("=== Data generation complete ===")
print(f"Output: {OUTPUT_DIR}")
