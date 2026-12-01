cmake_minimum_required(VERSION 3.22)
project(evolion_engine VERSION 0.1.0 LANGUAGES C CXX)

# Evolion C++ engine (docs/architecture/ARCHITECTURE.md §2).
#   evo_core       time (ADR-0002)
#   evo_animation  keyframes, easing, scene evaluation (ADR-0003; spike SP-3)
#   evo_project    operations, journal, snapshots, undo/redo, gestures (spike SP-7)
#   evo_renderer  draw list + software rasterizer (ADR-0008)
#   evolion_engine C API (shared/engine-api/evolion_engine.h, ADR-0005)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

if(ANDROID OR APPLE)
  set(_evo_shared_default ON)
else()
  set(_evo_shared_default OFF)
endif()
option(EVO_SHARED "Build evolion_engine as a shared library (mobile apps)" ${_evo_shared_default})
option(EVO_BUILD_TESTS "Build engine tests" ON)

set(EVO_WARNINGS -Wall -Wextra -Wpedantic)

if(EVO_SHARED)
  # Only the C API (EVO_API) is exported from the shared library.
  set(CMAKE_C_VISIBILITY_PRESET hidden)
  set(CMAKE_CXX_VISIBILITY_PRESET hidden)
  set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
  add_compile_options(-ffunction-sections -fdata-sections)
  if(MINGW)
    # Host DLL for Dart FFI tests: exports come from EVO_API (dllexport);
    # link the C++ runtime statically so the DLL has no runtime dependencies.
    add_link_options(-Wl,--gc-sections -static)
  elseif(NOT APPLE)
    # --exclude-libs hides symbols of statically linked archives (libc++).
    add_link_options(-Wl,--gc-sections -Wl,--exclude-libs,ALL)
  endif()
endif()

# Third-party (vendored): nlohmann/json (MIT), Dart API DL (BSD).
add_library(evo_json INTERFACE)
target_include_directories(evo_json INTERFACE third_party)

add_library(evo_core STATIC core/src/time.cpp)
target_include_directories(evo_core PUBLIC core/include)
target_compile_options(evo_core PRIVATE ${EVO_WARNINGS})

add_library(evo_animation STATIC animation/src/anim.cpp animation/src/scene.cpp animation/src/load.cpp)
target_include_directories(evo_animation PUBLIC animation/include)
target_link_libraries(evo_animation PUBLIC evo_core evo_json)
target_compile_options(evo_animation PRIVATE ${EVO_WARNINGS})

add_library(evo_project STATIC project/src/ops.cpp project/src/store.cpp project/src/project.cpp)
target_include_directories(evo_project PUBLIC project/include)
target_link_libraries(evo_project PUBLIC evo_core evo_json)
target_compile_options(evo_project PRIVATE ${EVO_WARNINGS})

add_library(evo_renderer STATIC renderer/src/render.cpp renderer/src/geometry.cpp renderer/src/raster.cpp renderer/src/text.cpp renderer/src/stb_impl.cpp)
target_include_directories(evo_renderer PUBLIC renderer/include PRIVATE third_party)
target_link_libraries(evo_renderer PUBLIC evo_animation evo_core evo_json)
target_compile_options(evo_renderer PRIVATE ${EVO_WARNINGS})

set(EVO_API_SOURCES
  api/src/evolion_engine.cpp
  api/src/render_api.cpp
  api/src/preview_api.cpp
  third_party/dart/dart_api_dl.c)
if(ANDROID)
  # JNI bridge for the Flutter SurfaceProducer (ADR-0008).
  list(APPEND EVO_API_SOURCES platform/android/preview_jni.cpp)
endif()
if(EVO_SHARED)
  add_library(evolion_engine SHARED ${EVO_API_SOURCES})
  set_target_properties(evolion_engine PROPERTIES CXX_VISIBILITY_PRESET hidden C_VISIBILITY_PRESET hidden)
else()
  add_library(evolion_engine STATIC ${EVO_API_SOURCES})
endif()
target_include_directories(evolion_engine PUBLIC ../shared/engine-api PRIVATE third_party/dart)
target_link_libraries(evolion_engine PRIVATE evo_project evo_animation evo_renderer)
if(ANDROID)
  target_link_libraries(evolion_engine PRIVATE android log)
endif()
target_compile_options(evolion_engine PRIVATE $<$<COMPILE_LANGUAGE:CXX>:${EVO_WARNINGS}>)

if(EVO_BUILD_TESTS AND NOT ANDROID)
  enable_testing()
  if(MINGW)
    set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -static")
  endif()
  add_executable(evo_tests
    tests/main.cpp
    tests/test_time.cpp
    tests/test_animation.cpp
    tests/test_project.cpp
    tests/test_api.cpp
    tests/test_render.cpp
    tests/test_preview.cpp)
  target_include_directories(evo_tests PRIVATE tests)
  target_link_libraries(evo_tests PRIVATE evolion_engine evo_project evo_animation evo_renderer)
  target_compile_definitions(evo_tests PRIVATE
    EVO_VECTORS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../shared/project-format/vectors"
    EVO_GOLDEN_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/golden"
    EVO_FONT_PATH="${CMAKE_CURRENT_SOURCE_DIR}/../apps/mobile/packages/evolion_ui/fonts/Inter-Variable.ttf")
  target_compile_options(evo_tests PRIVATE ${EVO_WARNINGS})
  add_test(NAME evo_tests COMMAND evo_tests ${CMAKE_CURRENT_BINARY_DIR}/test-work)
endif()
