cmake_minimum_required(VERSION 3.22.1)
project(evolion_sp0 LANGUAGES C CXX)

add_library(evolion_sp0 SHARED
    renderer.cpp
    third_party/dart/dart_api_dl.c
)

target_include_directories(evolion_sp0 PRIVATE third_party/dart)

target_compile_options(evolion_sp0 PRIVATE -fvisibility=hidden)

target_link_libraries(evolion_sp0
    android      # ANativeWindow, AChoreographer, ALooper
    EGL
    GLESv3
    log
)
