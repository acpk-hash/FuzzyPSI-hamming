#include <iostream>
#include <vector>
#include <set>
#include <map>
#include <memory>
#include <sstream>
#include <algorithm>
#include <cstring>

#include <seal/seal.h>

#include "cryptoTools/Common/Defines.h"
#include "cryptoTools/Common/block.h"
#include "cryptoTools/Crypto/PRNG.h"
#include "cryptoTools/Network/Channel.h"
#include "cryptoTools/Network/Session.h"
#include "cryptoTools/Network/IOService.h"

#include "band_okvs.h"
#include "elsh.h"
#include "utils.h"

using namespace osuCrypto;
using namespace seal;
using namespace band_okvs;

class FPSIReceiver {
public:
    FPSIReceiver(int n, int d, int delta, int L)
        : n_(n), d_(d), delta_(delta), L_(L) {
        prng_.SetSeed(block(987654, 321098));
        elsh_ = std::make_unique<ELSHFmap>(d, delta, L);
        initializeSEAL();
    }

    void initializeSEAL() {
        EncryptionParameters parms(scheme_type::bfv);
        size_t poly_modulus_degree = 8192;
        parms.set_poly_modulus_degree(poly_modulus_degree);
        parms.set_coeff_modulus(CoeffModulus::BFVDefault(poly_modulus_degree));
        parms.set_plain_modulus(PlainModulus::Batching(poly_modulus_degree, 20));

        context_ = std::make_shared<SEALContext>(parms);
        KeyGenerator keygen(*context_);
        secret_key_ = keygen.secret_key();
        keygen.create_public_key(public_key_);

        encryptor_ = std::make_unique<Encryptor>(*context_, public_key_);
        decryptor_ = std::make_unique<Decryptor>(*context_, secret_key_);
        evaluator_ = std::make_unique<Evaluator>(*context_);
        encoder_ = std::make_unique<BatchEncoder>(*context_);
    }

    void generateData() {
        std::cout << "Receiver: generating " << n_ << " vectors of dimension " << d_ << std::endl;
        W_.resize(n_);
        for (int i = 0; i < n_; ++i) {
            W_[i] = utils::generateRandomBinaryVector(d_, prng_);
        }
    }

    void runOffline(Channel& chl) {
        std::cout << "\n=== Receiver: Offline Phase ===" << std::endl;
        Timer timer;
        timer.start();

        ID_W_ = elsh_->computeIDBatch(W_);
        uint64_t id_count = 0;
        for (const auto& ids : ID_W_) id_count += ids.size();
        std::cout << "Receiver: " << id_count << " identifiers generated" << std::endl;

        // Build OKVS
        std::vector<block> okvs_keys;
        std::vector<block> okvs_values;
        for (int i = 0; i < n_; ++i) {
            for (const auto& id_str : ID_W_[i]) {
                std::hash<std::string> hasher;
                uint64_t hash_val = hasher(id_str);
                block key(hash_val, i);
                block value = utils::vectorToBlock(W_[i], 0);
                okvs_keys.push_back(key);
                okvs_values.push_back(value);
            }
        }

        double epsilon = 0.05;
        int m_okvs = static_cast<int>((1 + epsilon) * okvs_keys.size());
        int band_length = okvsBandLength(okvs_keys.size());

        BandOkvs okvs;
        okvs.Init(okvs_keys.size(), m_okvs, band_length,
                  block(prng_.get<uint64_t>(), prng_.get<uint64_t>()));
        okvs_encoded_.resize(okvs.Size());

        if (!okvs.Encode(okvs_keys.data(), okvs_values.data(), okvs_encoded_.data())) {
            throw std::runtime_error("OKVS encoding failed");
        }

        // Send OKVS
        uint64_t okvs_size = okvs_encoded_.size();
        chl.send(okvs_size);
        chl.send(okvs_encoded_.data(), okvs_size);
        offline_comm_.addSent(sizeof(uint64_t) + okvs_size * sizeof(block));

        // Send public key
        std::stringstream pk_stream;
        public_key_.save(pk_stream);
        std::string pk_str = pk_stream.str();
        chl.send(pk_str);
        offline_comm_.addSent(pk_str.size());

        // Build ID lookup: identifier string -> list of receiver vector indices
        for (int i = 0; i < n_; ++i) {
            for (const auto& id_str : ID_W_[i]) {
                id_to_vectors_[id_str].push_back(i);
            }
        }

        timer.stop();
        offline_time_ = timer.getElapsedSeconds();
        std::cout << "Receiver: offline done (" << offline_time_ << "s, "
                  << offline_comm_.getTotalMegabytes() << " MB)" << std::endl;
    }

    void runOnline(Channel& chl) {
        std::cout << "\n=== Receiver: Online Phase ===" << std::endl;
        Timer timer;
        timer.start();

        // Receive metadata
        int m_sender, L_sender;
        chl.recv(m_sender);
        chl.recv(L_sender);
        online_comm_.addReceived(2 * sizeof(int));

        int total_candidates = m_sender * L_sender;

        // Bulk receive all candidate vectors
        std::vector<uint8_t> batch_buffer(total_candidates * d_);
        chl.recv(batch_buffer.data(), batch_buffer.size());
        online_comm_.addReceived(batch_buffer.size());

        // Process all candidates with E-LSH matching
        std::set<int> matched_sender_indices;
        const auto& subsets = elsh_->getSubsets();

        for (int idx = 0; idx < total_candidates; ++idx) {
            int j = idx / L_sender;
            int ell = idx % L_sender;

            const uint8_t* q_ptr = &batch_buffer[idx * d_];

            // Compute sender's identifier for this (j, ell)
            if (ell < (int)subsets.size()) {
                int parity = 0;
                for (int dim : subsets[ell]) {
                    if (dim < d_) parity ^= q_ptr[dim];
                }
                std::string sender_id = std::to_string(ell) + "||" + std::to_string(parity);

                // Find matching receiver vectors
                auto it = id_to_vectors_.find(sender_id);
                if (it != id_to_vectors_.end()) {
                    for (int i : it->second) {
                        // Compute Hamming distance
                        int hamming_dist = 0;
                        const uint8_t* w_ptr = W_[i].data();
                        for (int t = 0; t < d_; ++t) {
                            hamming_dist += (q_ptr[t] ^ w_ptr[t]);
                        }
                        if (hamming_dist <= delta_) {
                            matched_sender_indices.insert(j);
                            goto next_candidate;
                        }
                    }
                }
            }
            next_candidate:;
        }

        // Send results
        int num_matches = matched_sender_indices.size();
        chl.send(num_matches);
        online_comm_.addSent(sizeof(int));

        std::vector<int> match_vec(matched_sender_indices.begin(), matched_sender_indices.end());
        if (num_matches > 0) {
            chl.send(match_vec.data(), num_matches);
            online_comm_.addSent(num_matches * sizeof(int));
        }

        timer.stop();
        online_time_ = timer.getElapsedSeconds();
        std::cout << "Receiver: online done (" << online_time_ << "s, "
                  << online_comm_.getTotalMegabytes() << " MB)" << std::endl;
        std::cout << "Receiver: " << total_candidates << " candidates, "
                  << num_matches << " matches found" << std::endl;
    }

    void printStatistics() {
        std::cout << "\n========================================" << std::endl;
        std::cout << "Receiver Statistics" << std::endl;
        std::cout << "========================================" << std::endl;
        std::cout << "Parameters: n=" << n_ << ", d=" << d_
                  << ", delta=" << delta_ << ", L=" << L_ << std::endl;
        std::cout << "Offline: " << offline_time_ << "s, "
                  << offline_comm_.getTotalMegabytes() << " MB" << std::endl;
        std::cout << "Online:  " << online_time_ << "s, "
                  << online_comm_.getTotalMegabytes() << " MB" << std::endl;
        std::cout << "Total:   " << (offline_time_ + online_time_) << "s, "
                  << (offline_comm_.getTotalMegabytes() + online_comm_.getTotalMegabytes())
                  << " MB" << std::endl;
        std::cout << "========================================" << std::endl;

        utils::saveStats("fpsi_stats.txt", "Receiver", offline_time_, online_time_,
                        offline_comm_, online_comm_, n_, d_, delta_);
    }

private:
    int okvsBandLength(int n) {
        if (n <= (1 << 14)) return 339;
        else if (n <= (1 << 16)) return 350;
        else if (n <= (1 << 18)) return 366;
        else if (n <= (1 << 20)) return 377;
        else if (n <= (1 << 22)) return 396;
        else if (n <= (1 << 24)) return 413;
        else { std::cerr << "OKVS size too large!" << std::endl; exit(-1); }
    }

    int n_, d_, delta_, L_;
    PRNG prng_;
    std::unique_ptr<ELSHFmap> elsh_;

    std::shared_ptr<SEALContext> context_;
    SecretKey secret_key_;
    PublicKey public_key_;
    std::unique_ptr<Encryptor> encryptor_;
    std::unique_ptr<Decryptor> decryptor_;
    std::unique_ptr<Evaluator> evaluator_;
    std::unique_ptr<BatchEncoder> encoder_;

    std::vector<std::vector<uint8_t>> W_;
    std::vector<std::set<std::string>> ID_W_;
    std::vector<block> okvs_encoded_;
    std::unordered_map<std::string, std::vector<int>> id_to_vectors_;

    double offline_time_ = 0, online_time_ = 0;
    CommStats offline_comm_, online_comm_;
};

int main(int argc, char** argv) {
    int n = 1024, d = 128, delta = 10, L = 32;
    int port = 12345;

    if (argc > 1) port = std::atoi(argv[1]);
    if (argc > 2) n = std::atoi(argv[2]);
    if (argc > 3) d = std::atoi(argv[3]);
    if (argc > 4) delta = std::atoi(argv[4]);
    if (argc > 5) L = std::atoi(argv[5]);

    std::cout << "========================================" << std::endl;
    std::cout << "FPSI Protocol - Receiver (HE-based)" << std::endl;
    std::cout << "Parameters: n=" << n << ", d=" << d
              << ", delta=" << delta << ", L=" << L << std::endl;
    std::cout << "========================================\n" << std::endl;

    try {
        FPSIReceiver receiver(n, d, delta, L);
        receiver.generateData();

        IOService ios;
        std::string address = "127.0.0.1:" + std::to_string(port);
        Session session(ios, address, SessionMode::Server);
        Channel chl = session.addChannel();

        receiver.runOffline(chl);
        receiver.runOnline(chl);
        receiver.printStatistics();
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    return 0;
}
