// Minimal test harness: no dependencies, works on host and device.
#pragma once

#include <cstdio>
#include <filesystem>
#include <functional>
#include <string>
#include <vector>

namespace check {

struct Test {
  const char* name;
  std::function<void()> fn;
};

inline std::vector<Test>& registry() {
  static std::vector<Test> tests;
  return tests;
}

inline int& failures() {
  static int n = 0;
  return n;
}

inline std::filesystem::path& workDir() {
  static std::filesystem::path dir;
  return dir;
}

struct Register {
  Register(const char* name, std::function<void()> fn) { registry().push_back({name, std::move(fn)}); }
};

}  // namespace check

#define TEST_CONCAT2(a, b) a##b
#define TEST_CONCAT(a, b) TEST_CONCAT2(a, b)
#define TEST(name)                                                                       \
  static void TEST_CONCAT(test_fn_, __LINE__)();                                         \
  static check::Register TEST_CONCAT(test_reg_, __LINE__)(name, TEST_CONCAT(test_fn_, __LINE__)); \
  static void TEST_CONCAT(test_fn_, __LINE__)()

#define CHECK(cond)                                                                   \
  do {                                                                                \
    if (!(cond)) {                                                                    \
      ++check::failures();                                                            \
      std::printf("    FAIL %s:%d  %s\n", __FILE__, __LINE__, #cond);                 \
    }                                                                                 \
  } while (0)

#define CHECK_THROWS(expr)                                                            \
  do {                                                                                \
    bool thrown_ = false;                                                             \
    try {                                                                             \
      expr;                                                                           \
    } catch (...) {                                                                   \
      thrown_ = true;                                                                 \
    }                                                                                 \
    if (!thrown_) {                                                                   \
      ++check::failures();                                                            \
      std::printf("    FAIL %s:%d  expected exception: %s\n", __FILE__, __LINE__, #expr); \
    }                                                                                 \
  } while (0)
