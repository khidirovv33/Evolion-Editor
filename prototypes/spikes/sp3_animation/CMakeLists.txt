cmake_minimum_required(VERSION 3.22)
project(evolion_sp3 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

add_library(evo_anim STATIC src/anim.cpp src/scene.cpp)
target_include_directories(evo_anim PUBLIC include)
target_compile_options(evo_anim PRIVATE -Wall -Wextra -Wpedantic)

add_executable(sp3_bench bench/bench.cpp)
target_link_libraries(sp3_bench PRIVATE evo_anim)

# The vector tests need nlohmann/json (third_party/json.hpp) and are built for
# the host only; the benchmark is also cross-compiled for Android.
if(NOT ANDROID)
  add_library(evo_load STATIC src/load.cpp)
  target_include_directories(evo_load PUBLIC include third_party)
  target_link_libraries(evo_load PUBLIC evo_anim)

  add_executable(sp3_tests tests/test_vectors.cpp)
  target_link_libraries(sp3_tests PRIVATE evo_load)
endif()

if(ANDROID)
  # Executables run via `adb shell` need to be position independent.
  set_target_properties(sp3_bench PROPERTIES POSITION_INDEPENDENT_CODE ON)
endif()
