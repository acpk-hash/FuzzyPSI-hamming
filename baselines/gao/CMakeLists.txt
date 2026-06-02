cmake_minimum_required(VERSION 3.22)
project(FPSI)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type")

set(GAO_LIBOTE_DIR "" CACHE PATH "Directory containing the libOTe CMake package")
set(GAO_LIB_ROOT "" CACHE PATH "Directory containing cryptoTools and libsodium libraries")
set(IPCL_DIR "" CACHE PATH "Directory containing the IPCL CMake package")
set(BLAKE3_LIB "${CMAKE_SOURCE_DIR}/BLAKE3/libblake3.so" CACHE FILEPATH "Path to the bundled BLAKE3 shared library")
set(GMPXX_LIB "/lib/x86_64-linux-gnu/libgmpxx.a" CACHE FILEPATH "Path to libgmpxx")
set(GMP_LIB "/lib/x86_64-linux-gnu/libgmp.a" CACHE FILEPATH "Path to libgmp")

include_directories(frontend)
include_directories(fuzzy_mapping)
include_directories(Goldwasser-Micali)
include_directories(RBOKVS)
include_directories(FPSI-for-Hamming)
include_directories(BLAKE3)

file(GLOB_RECURSE SRCS
	frontend/*.cpp
	fuzzy_mapping/*.cpp
    Goldwasser-Micali/*.cpp
    RBOKVS/*.cpp
    FPSI-for-Hamming/*.cpp
)

add_executable(main ${SRCS})
target_compile_options(main PUBLIC $<$<COMPILE_LANGUAGE:CXX>:-O2>)

find_package(libOTe REQUIRED HINTS "${GAO_LIBOTE_DIR}")
find_package(IPCL 2.0.0 REQUIRED HINTS "${IPCL_DIR}")

find_library(CRYPTOTOOLS_LIB cryptoTools HINTS "${GAO_LIB_ROOT}" "${GAO_LIB_ROOT}/lib" REQUIRED)
find_library(SODIUM_LIB sodium HINTS "${GAO_LIB_ROOT}" "${GAO_LIB_ROOT}/lib" REQUIRED)

if(NOT EXISTS "${BLAKE3_LIB}")
    message(FATAL_ERROR "BLAKE3_LIB does not exist: ${BLAKE3_LIB}")
endif()
if(NOT EXISTS "${GMPXX_LIB}")
    message(FATAL_ERROR "GMPXX_LIB does not exist: ${GMPXX_LIB}")
endif()
if(NOT EXISTS "${GMP_LIB}")
    message(FATAL_ERROR "GMP_LIB does not exist: ${GMP_LIB}")
endif()

target_link_libraries(main
    oc::libOTe
    ${CRYPTOTOOLS_LIB}
    ${SODIUM_LIB}
    ${BLAKE3_LIB}
    IPCL::ipcl
    ${GMPXX_LIB}
    ${GMP_LIB}
)
