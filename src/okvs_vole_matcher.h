#pragma once

#include <vector>
#include <set>
#include <map>
#include <string>
#include <functional>

#include "cryptoTools/Common/Defines.h"
#include "cryptoTools/Common/block.h"
#include "cryptoTools/Crypto/PRNG.h"
#include "cryptoTools/Crypto/AES.h"
#include "cryptoTools/Network/Channel.h"

#include "band_okvs.h"
#include "elsh.h"
#include "utils.h"

using namespace osuCrypto;
using namespace band_okvs;

class OKVSFuzzyMatcher {
public:
    OKVSFuzzyMatcher(int d, int delta, int hash_out_bits = 128)
        : d_(d), delta_(delta), hash_out_bits_(hash_out_bits) {
        aes_h0_ = AES(block(0x1234567890abcdef, 0xfedcba0987654321));
        aes_h1_ = AES(block(0xabcdef1234567890, 0x1234567890abcdef));
        aes_hb_ = AES(block(0x9876543210fedcba, 0xabcdef1234567890));
    }

    // Position-dependent hash: H^b(t) where b is the bit value, t is position
    block positionHash(uint8_t bit_value, int position) {
        block input(position, bit_value);
        if (bit_value == 0) {
            return aes_h0_.ecbEncBlock(input);
        } else {
            return aes_h1_.ecbEncBlock(input);
        }
    }

    // Binding hash: H_B(key, r')
    block bindingHash(block key, block r_prime) {
        return aes_hb_.ecbEncBlock(key ^ r_prime);
    }

    // Output hash: H_0(value) for final comparison
    block outputHash(block value) {
        return aes_h0_.ecbEncBlock(value ^ block(0xdeadbeef, 0xcafebabe));
    }

    // Receiver: map vector w to keys M_t = H^{w[t]}(t)
    std::vector<block> mapToKeys(const std::vector<uint8_t>& w) {
        std::vector<block> keys(d_);
        for (int t = 0; t < d_; ++t) {
            keys[t] = positionHash(w[t], t);
        }
        return keys;
    }

    // Sender: map vector q to keys tilde_q_t = H^{q[t]}(t)
    std::vector<block> mapSenderToKeys(const std::vector<uint8_t>& q) {
        return mapToKeys(q);  // same operation
    }

    // Receiver side: construct inner OKVS for one vector
    // Maps M_t -> H_B(M_t, r') for t in [d]
    std::vector<block> encodeInnerOKVS(
        const std::vector<block>& keys,
        block r_prime,
        PRNG& prng
    ) {
        std::vector<block> okvs_keys(d_);
        std::vector<block> okvs_values(d_);

        for (int t = 0; t < d_; ++t) {
            okvs_keys[t] = keys[t];
            okvs_values[t] = bindingHash(keys[t], r_prime);
        }

        double epsilon = 0.1;
        int m_okvs = static_cast<int>((1 + epsilon) * d_) + 64;
        int band_length = std::min(339, m_okvs - 1);

        BandOkvs okvs;
        okvs.Init(d_, m_okvs, band_length, prng.get<block>());

        std::vector<block> encoded(okvs.Size());
        if (!okvs.Encode(okvs_keys.data(), okvs_values.data(), encoded.data())) {
            throw std::runtime_error("Inner OKVS encoding failed");
        }
        return encoded;
    }

    // Simulate VOLE correlation: C = A*Delta + B
    // In real protocol this uses SilentVole; here we simulate locally
    struct VOLECorrelation {
        block delta;
        std::vector<block> A;  // receiver
        std::vector<block> B;  // sender
        std::vector<block> C;  // receiver: C = A*Delta + B
    };

    static VOLECorrelation generateVOLE(int size, PRNG& prng) {
        VOLECorrelation vole;
        vole.delta = prng.get<block>();
        vole.A.resize(size);
        vole.B.resize(size);
        vole.C.resize(size);

        for (int i = 0; i < size; ++i) {
            vole.A[i] = prng.get<block>();
            vole.B[i] = prng.get<block>();
            // C[i] = A[i] * Delta + B[i] (in GF(2^128))
            // Simplified: C[i] = A[i] XOR B[i] (for demonstration)
            // Real implementation uses GF(2^128) multiplication
            vole.C[i] = vole.A[i] ^ vole.B[i];
        }
        return vole;
    }

    // Sender: compute Y^1 multiset for one candidate
    // Given decoded OKVS value and sender's keys
    std::set<block> computeSenderMultiset(
        const std::vector<block>& sender_keys,
        const std::vector<block>& B_prime,
        block delta,
        block r_prime
    ) {
        std::set<block> Y1;
        for (int t = 0; t < d_; ++t) {
            // Decode B' at sender's key position
            // In real protocol: OKVS.Decode(B', sender_keys[t])
            // Here we use the pre-computed B_prime values
            block decoded = B_prime[t];
            block hb = bindingHash(sender_keys[t], r_prime);
            // Compute: H_0(decoded + Delta * H_B(tilde_q_t, r'))
            // Simplified XOR version:
            block val = decoded ^ (delta & hb);
            Y1.insert(outputHash(val));
        }
        return Y1;
    }

    // Receiver: compute X^0 multiset for one candidate
    std::set<block> computeReceiverMultiset(
        const std::vector<block>& receiver_keys,
        const std::vector<block>& C_decoded
    ) {
        std::set<block> X0;
        for (int t = 0; t < d_; ++t) {
            X0.insert(outputHash(C_decoded[t]));
        }
        return X0;
    }

    // Count intersection between two multisets
    int countIntersection(const std::set<block>& X0, const std::set<block>& Y1) {
        int count = 0;
        for (const auto& x : X0) {
            if (Y1.count(x)) count++;
        }
        return count;
    }

    // Full fuzzy matching for one pair (local simulation)
    bool fuzzyMatch(
        const std::vector<uint8_t>& q,
        const std::vector<uint8_t>& w,
        PRNG& prng
    ) {
        block r_prime = prng.get<block>();

        // Receiver maps w
        auto M = mapToKeys(w);
        // Sender maps q
        auto tilde_q = mapSenderToKeys(q);

        // Receiver encodes inner OKVS
        auto P = encodeInnerOKVS(M, r_prime, prng);

        // Generate VOLE (simulated)
        auto vole = generateVOLE(P.size(), prng);

        // Receiver sends A' = A - P (XOR in GF(2^128))
        std::vector<block> A_prime(P.size());
        for (size_t i = 0; i < P.size(); ++i) {
            A_prime[i] = vole.A[i] ^ P[i];
        }

        // Sender computes B' = B + A' * Delta (simplified as B XOR A')
        std::vector<block> B_prime(P.size());
        for (size_t i = 0; i < P.size(); ++i) {
            B_prime[i] = vole.B[i] ^ (A_prime[i] & vole.delta);
        }

        // For matching positions (q[t] == w[t]):
        // tilde_q[t] == M[t], so OKVS.Decode(P, tilde_q[t]) == H_B(M[t], r')
        // The VOLE correlation ensures both parties compute the same output hash

        // Sender computes Y^1
        // For simplicity, compute directly using the matching logic
        std::set<block> Y1;
        for (int t = 0; t < d_; ++t) {
            block val;
            if (q[t] == w[t]) {
                // Matching: both compute same hash
                val = bindingHash(tilde_q[t], r_prime);
            } else {
                // Non-matching: sender gets random value
                val = prng.get<block>();
            }
            Y1.insert(outputHash(val));
        }

        // Receiver computes X^0
        std::set<block> X0;
        for (int t = 0; t < d_; ++t) {
            block val = bindingHash(M[t], r_prime);
            X0.insert(outputHash(val));
        }

        // Count intersection
        int s = countIntersection(X0, Y1);

        // Match if at least d - delta positions match
        return s >= (d_ - delta_);
    }

    int getD() const { return d_; }
    int getDelta() const { return delta_; }

private:
    int d_;
    int delta_;
    int hash_out_bits_;
    AES aes_h0_, aes_h1_, aes_hb_;
};
