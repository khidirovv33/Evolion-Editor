cmake_minimum_required(VERSION 3.22)
project(evolion_sp7 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

# Self-contained executables on Windows (no libc++/runtime DLLs on PATH);
# the crash test spawns itself as a worker process.
if(MINGW)
  set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -static")
endif()

# nlohmann/json is shared with SP-3 (vendored single header, MIT).
set(JSON_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../sp3_animation/third_party)

add_library(evo_project STATIC src/ops.cpp src/store.cpp)
target_include_directories(evo_project PUBLIC include ${JSON_DIR})
target_compile_options(evo_project PRIVATE -Wall -Wextra -Wpedantic)

add_executable(sp7_tests tests/test_ops.cpp)
target_link_libraries(sp7_tests PRIVATE evo_project)

add_executable(sp7_crash tests/crash_test.cpp)
target_link_libraries(sp7_crash PRIVATE evo_project)

add_executable(sp7_bench bench/bench.cpp)
target_include_directories(sp7_bench PRIVATE tests)
target_link_libraries(sp7_bench PRIVATE evo_project)
