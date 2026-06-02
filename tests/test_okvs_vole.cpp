#include <iostream>
#include <vector>
#include <set>
#include <map>

#include "cryptoTools/Common/Defines.h"
#include "cryptoTools/Crypto/PRNG.h"

#include "okvs_vole_matcher.h"
#include "elsh.h"
#include "utils.h"

using namespace osuCrypto;

int main() {
    int d = 128, delta = 4, L = 32;
    PRNG prng;
    prng.SetSeed(block(333, 444));

    OKVSFuzzyMatcher matcher(d, delta);
    ELSHFmap elsh(d, delta, L);

    std::cout << "=== OKVS-VOLE Fuzzy Matching Correctness Test ===" << std::endl;
    std::cout << "Parameters: d=" << d << ", delta=" << delta << ", L=" << L << std::endl;
    std::cout << std::endl;

    // Test 1: Close pairs should match
    int num_close = 20, close_matches = 0;
    std::cout << "Test 1: Close pairs (H(q,w) <= " << delta << ")" << std::endl;
    for (int i = 0; i < num_close; ++i) {
        auto w = utils::generateRandomBinaryVector(d, prng);
        int dist = prng.get<uint32_t>() % (delta + 1);
        auto q = utils::generateVectorWithDistance(w, dist, prng);

        bool result = matcher.fuzzyMatch(q, w, prng);
        if (result) close_matches++;

        int actual_dist = utils::hammingDistance(q, w);
        if (!result) {
            std::cout << "  MISS: dist=" << actual_dist << std::endl;
        }
    }
    std::cout << "  Match rate: " << close_matches << "/" << num_close
              << " (" << (100.0 * close_matches / num_close) << "%)" << std::endl;

    // Test 2: Far pairs should not match
    int num_far = 20, far_matches = 0;
    std::cout << "Test 2: Far pairs (random, expected dist ~64)" << std::endl;
    for (int i = 0; i < num_far; ++i) {
        auto w = utils::generateRandomBinaryVector(d, prng);
        auto q = utils::generateRandomBinaryVector(d, prng);

        bool result = matcher.fuzzyMatch(q, w, prng);
        if (result) far_matches++;
    }
    std::cout << "  False match rate: " << far_matches << "/" << num_far
              << " (" << (100.0 * far_matches / num_far) << "%)" << std::endl;

    // Test 3: End-to-end OKVS-VOLE FPSI simulation
    std::cout << "\nTest 3: End-to-end OKVS-VOLE FPSI (local simulation)" << std::endl;
    int m = 64, n = 64;
    int injected = 10;

    std::vector<std::vector<uint8_t>> W(n), Q(m);
    for (int i = 0; i < n; ++i) W[i] = utils::generateRandomBinaryVector(d, prng);
    for (int i = 0; i < m; ++i) Q[i] = utils::generateRandomBinaryVector(d, prng);

    // Inject matches
    std::set<int> expected;
    for (int i = 0; i < injected; ++i) {
        int dist = prng.get<uint32_t>() % (delta + 1);
        Q[i] = utils::generateVectorWithDistance(W[i], dist, prng);
        expected.insert(i);
    }

    // E-LSH phase
    auto ID_Q = elsh.computeIDBatch(Q);
    auto ID_W = elsh.computeIDBatch(W);

    // Build receiver ID map
    std::multimap<std::string, int> id_map;
    for (int i = 0; i < n; ++i) {
        for (const auto& id : ID_W[i]) {
            id_map.insert({id, i});
        }
    }

    // OKVS-VOLE verification phase
    std::set<int> found;
    for (int j = 0; j < m; ++j) {
        for (const auto& id : ID_Q[j]) {
            auto range = id_map.equal_range(id);
            for (auto it = range.first; it != range.second; ++it) {
                int i = it->second;
                // Use OKVS-VOLE fuzzy matching
                bool match = matcher.fuzzyMatch(Q[j], W[i], prng);
                if (match) {
                    found.insert(j);
                }
            }
        }
    }

    int tp = 0, fn = 0, fp = 0;
    for (int idx : expected) {
        if (found.count(idx)) tp++;
        else fn++;
    }
    for (int idx : found) {
        if (!expected.count(idx)) {
            bool real = false;
            for (int i = 0; i < n; ++i) {
                if (utils::hammingDistance(Q[idx], W[i]) <= delta) {
                    real = true;
                    break;
                }
            }
            if (!real) fp++;
        }
    }

    std::cout << "  Injected: " << injected << std::endl;
    std::cout << "  Found: " << found.size() << std::endl;
    std::cout << "  True positives: " << tp << std::endl;
    std::cout << "  False negatives: " << fn << std::endl;
    std::cout << "  False positives: " << fp << std::endl;

    std::cout << "\n=== Summary ===" << std::endl;
    bool pass = (close_matches == num_close) && (far_matches == 0) && (tp == injected) && (fp == 0);
    if (pass) {
        std::cout << "ALL TESTS PASSED" << std::endl;
    } else {
        std::cout << "RESULTS:" << std::endl;
        if (close_matches < num_close)
            std::cout << "  - Close pair match rate: " << close_matches << "/" << num_close << std::endl;
        if (far_matches > 0)
            std::cout << "  - Far pair false matches: " << far_matches << std::endl;
        if (tp < injected)
            std::cout << "  - Missing matches: " << fn << std::endl;
        if (fp > 0)
            std::cout << "  - False positives: " << fp << std::endl;
    }

    return pass ? 0 : 1;
}
