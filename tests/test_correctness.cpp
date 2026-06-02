#include <iostream>
#include <vector>
#include <set>
#include <map>
#include <cstring>

#include "cryptoTools/Common/Defines.h"
#include "cryptoTools/Crypto/PRNG.h"

#include "elsh.h"
#include "utils.h"

using namespace osuCrypto;

int main() {
    int d = 128, delta = 4, L = 32;
    int num_tests = 100;
    int num_close_pairs = 50;
    int num_far_pairs = 50;

    PRNG prng;
    prng.SetSeed(block(111, 222));

    ELSHFmap elsh(d, delta, L);

    int close_collisions = 0;
    int far_collisions = 0;

    std::cout << "=== E-LSH Correctness Test ===" << std::endl;
    std::cout << "Parameters: d=" << d << ", delta=" << delta
              << ", L=" << L << ", k=" << elsh.getK() << std::endl;
    std::cout << std::endl;

    // Test 1: Close pairs (distance <= delta) should share at least one identifier
    std::cout << "Test 1: Close pairs (H(q,w) <= " << delta << ") should collide" << std::endl;
    for (int i = 0; i < num_close_pairs; ++i) {
        auto q = utils::generateRandomBinaryVector(d, prng);
        int dist = prng.get<uint32_t>() % (delta + 1);
        auto w = utils::generateVectorWithDistance(q, dist, prng);

        auto id_q = elsh.computeID(q);
        auto id_w = elsh.computeID(w);

        // Check intersection
        bool has_collision = false;
        for (const auto& id : id_q) {
            if (id_w.count(id)) {
                has_collision = true;
                break;
            }
        }
        if (has_collision) close_collisions++;

        int actual_dist = utils::hammingDistance(q, w);
        if (actual_dist > delta) {
            std::cerr << "ERROR: generateVectorWithDistance produced dist=" << actual_dist
                      << " > delta=" << delta << std::endl;
        }
    }

    std::cout << "  Close pair collision rate: " << close_collisions << "/" << num_close_pairs
              << " (" << (100.0 * close_collisions / num_close_pairs) << "%)" << std::endl;

    // Test 2: Far pairs (distance >> delta) should rarely collide
    std::cout << "Test 2: Far pairs (H(q,w) >> " << delta << ") collision rate" << std::endl;
    for (int i = 0; i < num_far_pairs; ++i) {
        auto q = utils::generateRandomBinaryVector(d, prng);
        auto w = utils::generateRandomBinaryVector(d, prng);

        auto id_q = elsh.computeID(q);
        auto id_w = elsh.computeID(w);

        bool has_collision = false;
        for (const auto& id : id_q) {
            if (id_w.count(id)) {
                has_collision = true;
                break;
            }
        }
        if (has_collision) far_collisions++;
    }

    std::cout << "  Far pair collision rate: " << far_collisions << "/" << num_far_pairs
              << " (" << (100.0 * far_collisions / num_far_pairs) << "%)" << std::endl;

    // Test 3: End-to-end FPSI correctness simulation
    std::cout << "\nTest 3: End-to-end FPSI correctness (local simulation)" << std::endl;
    int m = 64, n = 64;
    int injected_matches = 10;

    std::vector<std::vector<uint8_t>> W(n), Q(m);
    for (int i = 0; i < n; ++i) W[i] = utils::generateRandomBinaryVector(d, prng);
    for (int i = 0; i < m; ++i) Q[i] = utils::generateRandomBinaryVector(d, prng);

    // Inject known matches: Q[i] is close to W[i] for i < injected_matches
    std::set<int> expected_matches;
    for (int i = 0; i < injected_matches; ++i) {
        int dist = prng.get<uint32_t>() % (delta + 1);
        Q[i] = utils::generateVectorWithDistance(W[i], dist, prng);
        expected_matches.insert(i);
    }

    // Run E-LSH + verification
    auto ID_Q = elsh.computeIDBatch(Q);
    auto ID_W = elsh.computeIDBatch(W);

    // Build receiver ID map
    std::multimap<std::string, int> id_map;
    for (int i = 0; i < n; ++i) {
        for (const auto& id : ID_W[i]) {
            id_map.insert({id, i});
        }
    }

    // Find matches
    std::set<int> found_matches;
    for (int j = 0; j < m; ++j) {
        for (const auto& id : ID_Q[j]) {
            auto range = id_map.equal_range(id);
            for (auto it = range.first; it != range.second; ++it) {
                int i = it->second;
                int dist = utils::hammingDistance(Q[j], W[i]);
                if (dist <= delta) {
                    found_matches.insert(j);
                }
            }
        }
    }

    // Check results
    int true_positives = 0, false_negatives = 0;
    for (int idx : expected_matches) {
        if (found_matches.count(idx)) true_positives++;
        else false_negatives++;
    }

    int false_positives = 0;
    for (int idx : found_matches) {
        if (!expected_matches.count(idx)) {
            // Verify it's actually a match (not a false positive from our protocol)
            bool is_real_match = false;
            for (int i = 0; i < n; ++i) {
                if (utils::hammingDistance(Q[idx], W[i]) <= delta) {
                    is_real_match = true;
                    break;
                }
            }
            if (!is_real_match) false_positives++;
        }
    }

    std::cout << "  Injected matches: " << injected_matches << std::endl;
    std::cout << "  Found matches: " << found_matches.size() << std::endl;
    std::cout << "  True positives: " << true_positives << std::endl;
    std::cout << "  False negatives (missed): " << false_negatives << std::endl;
    std::cout << "  False positives: " << false_positives << std::endl;

    std::cout << "\n=== Summary ===" << std::endl;
    bool pass = (close_collisions >= num_close_pairs * 0.9) &&
                (true_positives >= injected_matches - 1) &&
                (false_positives == 0);

    if (pass) {
        std::cout << "ALL TESTS PASSED" << std::endl;
    } else {
        std::cout << "SOME TESTS FAILED" << std::endl;
        if (close_collisions < num_close_pairs * 0.9)
            std::cout << "  - Close pair collision rate too low" << std::endl;
        if (true_positives < injected_matches - 1)
            std::cout << "  - Too many false negatives" << std::endl;
        if (false_positives > 0)
            std::cout << "  - False positives detected" << std::endl;
    }

    return pass ? 0 : 1;
}
