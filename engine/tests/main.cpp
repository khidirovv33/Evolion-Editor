#include <cstdio>

#include "check.h"

int main(int argc, char** argv) {
  check::workDir() = argc > 1 ? std::filesystem::path(argv[1]) : std::filesystem::path("test-work");
  std::filesystem::remove_all(check::workDir());
  std::filesystem::create_directories(check::workDir());
  for (const auto& t : check::registry()) {
    const int before = check::failures();
    try {
      t.fn();
    } catch (const std::exception& e) {
      ++check::failures();
      std::printf("    FAIL uncaught exception: %s\n", e.what());
    }
    std::printf("%s %s\n", check::failures() == before ? "ok  " : "FAIL", t.name);
  }
  std::printf("\n%zu tests, %d failed checks\n", check::registry().size(), check::failures());
  return check::failures() == 0 ? 0 : 1;
}
