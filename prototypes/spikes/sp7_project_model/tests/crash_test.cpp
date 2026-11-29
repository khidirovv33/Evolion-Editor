// SP-7 crash test (TECH_SPIKES.md): kill the writer at a random moment, then
// recover and check that
//   1. the project always opens;
//   2. no acknowledged transaction is lost, at most one unacknowledged one;
//   3. the recovered project equals a clean in-memory replay of 1..revision.
//
// Usage: sp7_crash <work-dir> [iterations]
//        sp7_crash --worker <package-dir> <seed>        (internal)
//
// Note: killing a process keeps OS file caches, so this proves atomic rename,
// journal ordering and torn-tail handling, not durability on power loss
// (that relies on fsync, which apply() calls before acknowledging).
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <random>
#include <string>
#include <thread>

#include "evo/store.h"
#include "gen.h"

#ifdef _WIN32
#define NOMINMAX
#include <windows.h>
#else
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

namespace fs = std::filesystem;
using evo::json;

namespace {

constexpr int kBaseLayers = 12;
constexpr int kBaseKeys = 120;

json baseProject() { return gen::project(kBaseLayers, kBaseKeys, 20); }

int worker(const fs::path& dir, uint32_t seed) {
  auto store = evo::ProjectStore::create(dir, baseProject());
  std::FILE* ack = std::fopen((dir / "ack.log").string().c_str(), "wb");
  for (int64_t seq = 1;; ++seq) {
    store.apply(gen::tx(seed, seq, store.project()));
    // Durable in the journal: acknowledge (as the UI would show "saved").
    std::fprintf(ack, "%lld\n", static_cast<long long>(seq));
    std::fflush(ack);
    if (seq % 40 == 0) store.snapshot();
  }
}

int64_t lastAck(const fs::path& dir) {
  std::ifstream f(dir / "ack.log");
  long long v = 0, last = 0;
  while (f >> v) last = v;
  return last;
}

/// Starts the worker, lets it run for `ms`, then kills it hard.
bool runAndKill(const std::string& self, const fs::path& dir, uint32_t seed, int ms) {
#ifdef _WIN32
  std::string cmd = "\"" + self + "\" --worker \"" + dir.string() + "\" " + std::to_string(seed);
  STARTUPINFOA si{};
  si.cb = sizeof si;
  PROCESS_INFORMATION pi{};
  if (!CreateProcessA(nullptr, cmd.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
    return false;
  }
  std::this_thread::sleep_for(std::chrono::milliseconds(ms));
  TerminateProcess(pi.hProcess, 9);
  WaitForSingleObject(pi.hProcess, INFINITE);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  return true;
#else
  const pid_t pid = fork();
  if (pid == 0) {
    execl(self.c_str(), self.c_str(), "--worker", dir.c_str(), std::to_string(seed).c_str(), nullptr);
    _exit(127);
  }
  std::this_thread::sleep_for(std::chrono::milliseconds(ms));
  kill(pid, SIGKILL);
  int status = 0;
  waitpid(pid, &status, 0);
  return true;
#endif
}

}  // namespace

int main(int argc, char** argv) {
  if (argc >= 4 && std::string(argv[1]) == "--worker") {
    return worker(argv[2], uint32_t(std::stoul(argv[3])));
  }
  const fs::path root = argc > 1 ? fs::path(argv[1]) : fs::path("crash-work");
  const int iterations = argc > 2 ? std::atoi(argv[2]) : 1000;
  fs::create_directories(root);

  std::mt19937 rng(2026);
  int failures = 0, usedBackup = 0, droppedTail = 0, unackedKept = 0;
  long long totalTx = 0, totalReplayed = 0;
  const auto started = std::chrono::steady_clock::now();

  for (int it = 0; it < iterations; ++it) {
    const fs::path dir = root / ("run" + std::to_string(it % 4));  // reuse a few dirs
    fs::remove_all(dir);
    const uint32_t seed = 1000 + uint32_t(it);
    const int ms = 15 + int(rng() % 250);
    if (!runAndKill(argv[0], dir, seed, ms)) {
      std::printf("cannot start worker\n");
      return 2;
    }
    if (!fs::exists(dir / "project.json")) continue;  // killed before the package existed

    const int64_t acked = lastAck(dir);
    try {
      evo::RecoveryReport rep;
      auto store = evo::ProjectStore::open(dir, &rep);
      const int64_t rev = store.revision();
      usedBackup += rep.usedBackup;
      droppedTail += rep.droppedTail;
      totalReplayed += rep.replayed;
      totalTx += rev;
      if (rev < acked) {
        ++failures;
        std::printf("FAIL run %d: lost acknowledged tx (revision %lld < ack %lld)\n", it, (long long)rev,
                    (long long)acked);
        continue;
      }
      if (rev > acked + 1) {
        ++failures;
        std::printf("FAIL run %d: revision %lld beyond ack+1 (%lld)\n", it, (long long)rev, (long long)acked);
        continue;
      }
      unackedKept += rev == acked + 1;
      // Clean replay must match exactly.
      json expected = baseProject();
      for (int64_t seq = 1; seq <= rev; ++seq) evo::applyTx(expected, gen::tx(seed, seq, expected));
      json got = store.project();
      got["meta"].erase("revision");
      expected["meta"].erase("revision");
      if (got != expected) {
        ++failures;
        std::printf("FAIL run %d: recovered project differs from replay at revision %lld\n", it, (long long)rev);
      }
    } catch (const std::exception& e) {
      ++failures;
      std::printf("FAIL run %d: cannot open: %s\n", it, e.what());
    }
    if ((it + 1) % 100 == 0) std::printf("  %d / %d runs\n", it + 1, iterations);
  }

  const double secs = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
  std::printf("\n%d kills in %.0f s: failures %d | recovered %lld transactions (replayed from journal %lld)\n",
              iterations, secs, failures, totalTx, totalReplayed);
  std::printf("torn journal tail dropped: %d | snapshot fallback to backup: %d | unacknowledged tx kept: %d\n",
              droppedTail, usedBackup, unackedKept);
  // Keep one recovered project for the JS validator.
  return failures == 0 ? 0 : 1;
}
