cmake_minimum_required(VERSION 3.15)
project(FPSI_Protocol VERSION 1.0.0)

add_definitions(-DENABLE_BOOST)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# 编译选项
set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -O3 -march=native -pthread -fPIC")

# Dependency roots. Pass these explicitly with -D... or environment-backed wrappers.
set(VOLEPSI_ROOT "" CACHE PATH "volePSI/libOTe install prefix")
set(LIB_ROOT "" CACHE PATH "Prefix containing libbandokvs, libOTe, cryptoTools, coproto, macoro, and volePSI")
set(SEAL_ROOT "" CACHE PATH "Microsoft SEAL source/build root")
set(BANDOKVS_ROOT "" CACHE PATH "Band OKVS include root")
set(VOLEPSI_SOURCE_ROOT "" CACHE PATH "Additional volePSI source include root, if needed")

# 包含目录 - 按正确顺序
include_directories(
    ${CMAKE_SOURCE_DIR}
    ${CMAKE_SOURCE_DIR}/src
    ${VOLEPSI_ROOT}/include
    ${VOLEPSI_ROOT}/include/cryptoTools
    ${VOLEPSI_ROOT}/include/libOTe
    ${VOLEPSI_ROOT}/include/coproto
    ${VOLEPSI_ROOT}/include/macoro
    ${BANDOKVS_ROOT}
    ${VOLEPSI_SOURCE_ROOT}
    ${SEAL_ROOT}/native/src
    ${SEAL_ROOT}/build/native/src
)

# 库目录
link_directories(
    ${LIB_ROOT}/lib
    ${SEAL_ROOT}/build/lib
)

foreach(required_var VOLEPSI_ROOT LIB_ROOT SEAL_ROOT BANDOKVS_ROOT)
    if(NOT ${required_var})
        message(FATAL_ERROR "${required_var} is not set. Pass it with -D${required_var}=... or use scripts/build_release.sh.")
    endif()
endforeach()

# 查找必需的库
find_library(BANDOKVS_LIB bandokvs PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(LIBOTE_LIB libOTe PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(CRYPTOTOOLS_LIB cryptoTools PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(COPROTO_LIB coproto PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(MACORO_LIB macoro PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(VOLEPSI_LIB volePSI PATHS ${LIB_ROOT}/lib REQUIRED)
find_library(SEAL_LIB NAMES seal-4.1 seal PATHS ${SEAL_ROOT}/build/lib ${LIB_ROOT}/lib REQUIRED)
find_library(ZSTD_LIB zstd PATHS ${SEAL_ROOT}/build/lib ${LIB_ROOT}/lib REQUIRED)
find_library(Z_LIB z PATHS ${SEAL_ROOT}/build/lib ${LIB_ROOT}/lib REQUIRED)

# 工具库
add_library(fpsi_utils STATIC
    src/utils.cpp
    src/elsh.cpp
)

target_link_libraries(fpsi_utils
    ${BANDOKVS_LIB}
    ${LIBOTE_LIB}
    ${CRYPTOTOOLS_LIB}
    ${COPROTO_LIB}
    ${MACORO_LIB}
    ${VOLEPSI_LIB}
    ${SEAL_LIB}
    ${ZSTD_LIB}
    ${Z_LIB}
    pthread
    dl
    rt
)

# Sender executable
add_executable(fpsi_sender src/fpsi_sender.cpp)
target_link_libraries(fpsi_sender 
    fpsi_utils
    ${CRYPTOTOOLS_LIB}
    ${COPROTO_LIB}
    pthread
)

# Receiver executable
add_executable(fpsi_receiver src/fpsi_receiver.cpp)
target_link_libraries(fpsi_receiver 
    fpsi_utils
    ${CRYPTOTOOLS_LIB}
    ${COPROTO_LIB}
    pthread
)

# 打印调试信息
message(STATUS "CRYPTOTOOLS_LIB: ${CRYPTOTOOLS_LIB}")
message(STATUS "COPROTO_LIB: ${COPROTO_LIB}")
message(STATUS "SEAL_LIB: ${SEAL_LIB}")
message(STATUS "BANDOKVS_ROOT: ${BANDOKVS_ROOT}")

# Correctness test
add_executable(test_correctness tests/test_correctness.cpp)
target_link_libraries(test_correctness
    fpsi_utils
    ${CRYPTOTOOLS_LIB}
    pthread
)

# OKVS-VOLE test
add_executable(test_okvs_vole tests/test_okvs_vole.cpp)
target_link_libraries(test_okvs_vole
    fpsi_utils
    ${BANDOKVS_LIB}
    ${CRYPTOTOOLS_LIB}
    pthread
)

# Real data test
add_executable(test_real_data tests/test_real_data.cpp)
target_link_libraries(test_real_data
    fpsi_utils
    ${CRYPTOTOOLS_LIB}
    pthread
)

# 安装规则
install(TARGETS fpsi_sender fpsi_receiver test_correctness test_okvs_vole test_real_data
    RUNTIME DESTINATION bin
)
