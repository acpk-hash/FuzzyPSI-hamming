#include <iostream>
#include <vector>
#include <set>
#include <map>
#include <memory>
#include <sstream>
#include <algorithm>
#include <random>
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

class FPSISender {
public:
    FPSISender(int m, int d, int delta, int L)
        : m_(m), d_(d), delta_(delta), L_(L) {
        prng_.SetSeed(block(123456, 789012));
        elsh_ = std::make_unique<ELSHFmap>(d, delta, L);
    }

    void generateData() {
        std::cout << "Sender: generating " << m_ << " vectors of dimension " << d_ << std::endl;
        Q_.resize(m_);
        for (int i = 0; i < m_; ++i) {
            Q_[i] = utils::generateRandomBinaryVector(d_, prng_);
        }
    }

    void runOffline(Channel& chl) {
        std::cout << "\n=== Sender: Offline Phase ===" << std::endl;
        Timer timer;
        timer.start();

        ID_Q_ = elsh_->computeIDBatch(Q_);
        uint64_t id_count = 0;
        for (const auto& ids : ID_Q_) id_count += ids.size();
        std::cout << "Sender: " << id_count << " identifiers generated" << std::endl;

        // Receive OKVS encoding
        uint64_t okvs_size;
        chl.recv(okvs_size);
        okvs_encoded_.resize(okvs_size);
        chl.recv(okvs_encoded_.data(), okvs_size);
        offline_comm_.addReceived(sizeof(uint64_t) + okvs_size * sizeof(block));

        // Receive SEAL public key
        std::string pk_str;
        chl.recv(pk_str);
        offline_comm_.addReceived(pk_str.size());

        // Initialize SEAL
        EncryptionParameters parms(scheme_type::bfv);
        size_t poly_modulus_degree = 8192;
        parms.set_poly_modulus_degree(poly_modulus_degree);
        parms.set_coeff_modulus(CoeffModulus::BFVDefault(poly_modulus_degree));
        parms.set_plain_modulus(PlainModulus::Batching(poly_modulus_degree, 20));
        context_ = std::make_shared<SEALContext>(parms);

        std::stringstream pk_stream(pk_str);
        PublicKey public_key;
        public_key.load(*context_, pk_stream);
        encryptor_ = std::make_unique<Encryptor>(*context_, public_key);
        evaluator_ = std::make_unique<Evaluator>(*context_);
        encoder_ = std::make_unique<BatchEncoder>(*context_);

        timer.stop();
        offline_time_ = timer.getElapsedSeconds();
        std::cout << "Sender: offline done (" << offline_time_ << "s, "
                  << offline_comm_.getTotalMegabytes() << " MB)" << std::endl;
    }

    void runOnline(Channel& chl) {
        std::cout << "\n=== Sender: Online Phase ===" << std::endl;
        Timer timer;
        timer.start();

        // Send metadata: m, L, d
        chl.send(m_);
        chl.send(L_);
        online_comm_.addSent(2 * sizeof(int));

        // Batch all candidate vectors into a single buffer
        // Layout: for each j in [m], for each l in [L]: d bytes of q_j
        int total_candidates = m_ * L_;
        std::vector<uint8_t> batch_buffer(total_candidates * d_);

        int idx = 0;
        for (int j = 0; j < m_; ++j) {
            for (int ell = 0; ell < L_; ++ell) {
                std::memcpy(&batch_buffer[idx * d_], Q_[j].data(), d_);
                idx++;
            }
        }

        // Single bulk send
        chl.send(batch_buffer.data(), batch_buffer.size());
        online_comm_.addSent(batch_buffer.size());

        // Receive match results
        int num_matches;
        chl.recv(num_matches);
        online_comm_.addReceived(sizeof(int));

        matched_indices_.resize(num_matches);
        if (num_matches > 0) {
            chl.recv(matched_indices_.data(), num_matches);
            online_comm_.addReceived(num_matches * sizeof(int));
        }

        timer.stop();
        online_time_ = timer.getElapsedSeconds();
        std::cout << "Sender: online done (" << online_time_ << "s, "
                  << online_comm_.getTotalMegabytes() << " MB)" << std::endl;
        std::cout << "Sender: " << total_candidates << " candidates, "
                  << num_matches << " matches found" << std::endl;
    }

    void printStatistics() {
        std::cout << "\n========================================" << std::endl;
        std::cout << "Sender Statistics" << std::endl;
        std::cout << "========================================" << std::endl;
        std::cout << "Parameters: m=" << m_ << ", d=" << d_
                  << ", delta=" << delta_ << ", L=" << L_ << std::endl;
        std::cout << "Offline: " << offline_time_ << "s, "
                  << offline_comm_.getTotalMegabytes() << " MB" << std::endl;
        std::cout << "Online:  " << online_time_ << "s, "
                  << online_comm_.getTotalMegabytes() << " MB" << std::endl;
        std::cout << "Total:   " << (offline_time_ + online_time_) << "s, "
                  << (offline_comm_.getTotalMegabytes() + online_comm_.getTotalMegabytes())
                  << " MB" << std::endl;
        std::cout << "========================================" << std::endl;

        utils::saveStats("fpsi_stats.txt", "Sender", offline_time_, online_time_,
                        offline_comm_, online_comm_, m_, d_, delta_);
    }

    const std::vector<std::vector<uint8_t>>& getQ() const { return Q_; }

private:
    int m_, d_, delta_, L_;
    PRNG prng_;
    std::unique_ptr<ELSHFmap> elsh_;
    std::shared_ptr<SEALContext> context_;
    std::unique_ptr<Encryptor> encryptor_;
    std::unique_ptr<Evaluator> evaluator_;
    std::unique_ptr<BatchEncoder> encoder_;

    std::vector<std::vector<uint8_t>> Q_;
    std::vector<std::set<std::string>> ID_Q_;
    std::vector<block> okvs_encoded_;
    std::vector<int> matched_indices_;

    double offline_time_ = 0, online_time_ = 0;
    CommStats offline_comm_, online_comm_;
};

int main(int argc, char** argv) {
    int m = 1024, d = 128, delta = 10, L = 32;
    std::string ip = "127.0.0.1";
    int port = 12345;

    if (argc > 1) ip = argv[1];
    if (argc > 2) port = std::atoi(argv[2]);
    if (argc > 3) m = std::atoi(argv[3]);
    if (argc > 4) d = std::atoi(argv[4]);
    if (argc > 5) delta = std::atoi(argv[5]);
    if (argc > 6) L = std::atoi(argv[6]);

    std::cout << "========================================" << std::endl;
    std::cout << "FPSI Protocol - Sender (HE-based)" << std::endl;
    std::cout << "Parameters: m=" << m << ", d=" << d
              << ", delta=" << delta << ", L=" << L << std::endl;
    std::cout << "========================================\n" << std::endl;

    try {
        FPSISender sender(m, d, delta, L);
        sender.generateData();

        IOService ios;
        Session session(ios, ip, (u32)port, SessionMode::Client);
        Channel chl = session.addChannel();

        sender.runOffline(chl);
        sender.runOnline(chl);
        sender.printStatistics();
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    return 0;
}
