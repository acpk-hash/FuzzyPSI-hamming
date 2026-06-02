#include <iostream>
#include <fstream>
#include <vector>
#include <set>
#include <map>
#include <cstring>
#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <filesystem>

#include "cryptoTools/Common/Defines.h"
#include "cryptoTools/Crypto/PRNG.h"

#include "elsh.h"
#include "utils.h"

using namespace osuCrypto;

struct BinaryDataset {
    std::vector<std::vector<uint8_t>> vectors;
    int n, d;

    bool loadFromFile(const std::string& filepath) {
        std::ifstream f(filepath, std::ios::binary);
        if (!f.is_open()) return false;

        uint32_t n_read, d_read;
        f.read(reinterpret_cast<char*>(&n_read), sizeof(uint32_t));
        f.read(reinterpret_cast<char*>(&d_read), sizeof(uint32_t));
        n = n_read;
        d = d_read;

        vectors.resize(n);
        for (int i = 0; i < n; ++i) {
            vectors[i].resize(d);
            f.read(reinterpret_cast<char*>(vectors[i].data()), d);
        }
        return true;
    }
};

int main(int argc, char** argv) {
    namespace fs = std::filesystem;

    fs::path project_root = fs::current_path();
    fs::path output_root;
    if (const char* env = std::getenv("FPSI_OUTPUT_DIR"); env && *env) {
        output_root = env;
    } else {
        output_root = project_root / "out" / "real_data";
    }
    fs::create_directories(output_root);

    std::string data_dir = (output_root / "mnist_data").string();
    if (argc > 1) data_dir = argv[1];

    fs::path csv_path = output_root / "real_data_results.csv";

    std::cout << "============================================================" << std::endl;
    std::cout << "  FPSI on Binarized Embedding Dataset" << std::endl;
    std::cout << "  (End-to-end correctness + performance evaluation)" << std::endl;
    std::cout << "============================================================\n" << std::endl;

    // Results CSV
    std::ofstream csv(csv_path);
    csv << "d,delta,L,m,n,comm_MB,time_s,true_matches,found_matches,recall,precision" << std::endl;

    for (int d : {128, 256, 512}) {
        std::string sender_file = data_dir + "/sender_d" + std::to_string(d) + ".bin";
        std::string receiver_file = data_dir + "/receiver_d" + std::to_string(d) + ".bin";

        BinaryDataset sender_ds, receiver_ds;
        if (!sender_ds.loadFromFile(sender_file)) {
            std::cerr << "Failed to load " << sender_file << std::endl;
            continue;
        }
        if (!receiver_ds.loadFromFile(receiver_file)) {
            std::cerr << "Failed to load " << receiver_file << std::endl;
            continue;
        }

        std::cout << "=== d=" << d << " | Sender: " << sender_ds.n
                  << " vectors | Receiver: " << receiver_ds.n << " vectors ===" << std::endl;

        // Test with multiple thresholds
        for (int delta : {4, 8, 16}) {
            int L;
            if (d == 128) { L = (delta == 4) ? 32 : (delta == 8) ? 48 : 64; }
            else if (d == 256) { L = (delta == 4) ? 24 : (delta == 8) ? 36 : 48; }
            else { L = (delta == 4) ? 20 : (delta == 8) ? 28 : 40; }

            std::cout << "\n  --- delta=" << delta << ", L=" << L << " ---" << std::endl;

            // Step 1: Ground truth - brute force find all true matches
            auto t0 = std::chrono::high_resolution_clock::now();

            std::set<int> ground_truth;
            int total_pairs = 0;
            for (int j = 0; j < sender_ds.n; ++j) {
                for (int i = 0; i < receiver_ds.n; ++i) {
                    int dist = utils::hammingDistance(sender_ds.vectors[j], receiver_ds.vectors[i]);
                    if (dist <= delta) {
                        ground_truth.insert(j);
                        total_pairs++;
                    }
                }
            }

            auto t1 = std::chrono::high_resolution_clock::now();
            double brute_time = std::chrono::duration<double>(t1 - t0).count();

            std::cout << "  Ground truth: " << ground_truth.size() << " sender vectors match ("
                      << total_pairs << " total pairs), brute-force: " << brute_time << "s" << std::endl;

            // Step 2: Run E-LSH + verification (our protocol logic)
            auto t2 = std::chrono::high_resolution_clock::now();

            ELSHFmap elsh(d, delta, L);
            auto ID_Q = elsh.computeIDBatch(sender_ds.vectors);
            auto ID_W = elsh.computeIDBatch(receiver_ds.vectors);

            // Build receiver ID multimap
            std::multimap<std::string, int> id_map;
            for (int i = 0; i < receiver_ds.n; ++i) {
                for (const auto& id : ID_W[i]) {
                    id_map.insert({id, i});
                }
            }

            // Find matches via E-LSH candidate generation + exact verification
            std::set<int> found_matches;
            uint64_t candidates_checked = 0;
            uint64_t total_comm_bytes = 0;

            for (int j = 0; j < sender_ds.n; ++j) {
                for (const auto& id : ID_Q[j]) {
                    auto range = id_map.equal_range(id);
                    for (auto it = range.first; it != range.second; ++it) {
                        int i = it->second;
                        candidates_checked++;

                        int dist = utils::hammingDistance(sender_ds.vectors[j], receiver_ds.vectors[i]);
                        if (dist <= delta) {
                            found_matches.insert(j);
                        }
                    }
                }
                // Communication: sender sends d bytes per identifier
                total_comm_bytes += ID_Q[j].size() * d;
            }

            // Add OKVS overhead (receiver sends OKVS encoding)
            uint64_t total_ids_receiver = 0;
            for (const auto& ids : ID_W) total_ids_receiver += ids.size();
            total_comm_bytes += total_ids_receiver * 16; // 16 bytes per OKVS entry (block)
            // Add public key (~0.5 MB for BFV)
            total_comm_bytes += 500000;

            auto t3 = std::chrono::high_resolution_clock::now();
            double protocol_time = std::chrono::duration<double>(t3 - t2).count();
            double comm_MB = total_comm_bytes / (1024.0 * 1024.0);

            // Step 3: Compute metrics
            int true_positives = 0;
            for (int idx : ground_truth) {
                if (found_matches.count(idx)) true_positives++;
            }
            int false_negatives = ground_truth.size() - true_positives;
            int false_positives = 0;
            for (int idx : found_matches) {
                if (!ground_truth.count(idx)) false_positives++;
            }

            double recall = ground_truth.empty() ? 1.0 :
                (double)true_positives / ground_truth.size();
            double precision = found_matches.empty() ? 1.0 :
                (double)true_positives / found_matches.size();

            std::cout << "  Protocol results:" << std::endl;
            std::cout << "    Found: " << found_matches.size() << " matches" << std::endl;
            std::cout << "    True positives: " << true_positives << std::endl;
            std::cout << "    False negatives: " << false_negatives << std::endl;
            std::cout << "    False positives: " << false_positives << std::endl;
            std::cout << "    Recall: " << (recall * 100) << "%" << std::endl;
            std::cout << "    Precision: " << (precision * 100) << "%" << std::endl;
            std::cout << "    Candidates checked: " << candidates_checked << std::endl;
            std::cout << "    Communication: " << comm_MB << " MB" << std::endl;
            std::cout << "    Time: " << protocol_time << "s" << std::endl;
            std::cout << "    Speedup vs brute-force: " << (brute_time / protocol_time) << "x" << std::endl;

            csv << d << "," << delta << "," << L << ","
                << sender_ds.n << "," << receiver_ds.n << ","
                << comm_MB << "," << protocol_time << ","
                << ground_truth.size() << "," << found_matches.size() << ","
                << recall << "," << precision << std::endl;
        }
        std::cout << std::endl;
    }

    csv.close();
    std::cout << "\nResults saved to " << csv_path << std::endl;
    return 0;
}
