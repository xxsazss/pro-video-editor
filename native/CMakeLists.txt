cmake_minimum_required(VERSION 3.22.1)
project(pro_native CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(pro_native SHARED
    roto_refine.cpp
    outpaint_fill.cpp
    pro_native_ffi.cpp
)

target_include_directories(pro_native PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_options(pro_native PRIVATE -Wall -Wextra)
