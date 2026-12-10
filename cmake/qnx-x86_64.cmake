# CMake toolchain file: cross-compile for QNX SDP 8.0, x86_64 target (QEMU).
#
# Use it from a shell where the QNX environment is loaded:
#   source ~/qnx800/qnxsdp-env.sh
#   cmake -S third_party/acados -B build/qnx-x86_64 \
#         -DCMAKE_TOOLCHAIN_FILE=cmake/qnx-x86_64.cmake ...
#
# qcc is QNX's compiler driver. "-V" picks the backend: gcc, targeting
# ntox86_64 (QNX Neutrino on x86_64).

if(NOT DEFINED ENV{QNX_HOST} OR NOT DEFINED ENV{QNX_TARGET})
  message(FATAL_ERROR
    "QNX_HOST / QNX_TARGET are not set. Run: source ~/qnx800/qnxsdp-env.sh")
endif()

set(CMAKE_SYSTEM_NAME QNX)
set(CMAKE_SYSTEM_VERSION 8.0.0)
set(CMAKE_SYSTEM_PROCESSOR x86_64)

set(QNX_HOST   "$ENV{QNX_HOST}")
set(QNX_TARGET "$ENV{QNX_TARGET}")
set(QNX_ARCH   ntox86_64)

set(CMAKE_C_COMPILER   "${QNX_HOST}/usr/bin/qcc")
set(CMAKE_CXX_COMPILER "${QNX_HOST}/usr/bin/q++")
set(CMAKE_ASM_COMPILER "${QNX_HOST}/usr/bin/qcc")
set(CMAKE_C_COMPILER_TARGET   gcc_${QNX_ARCH})
set(CMAKE_CXX_COMPILER_TARGET gcc_${QNX_ARCH})
set(CMAKE_ASM_COMPILER_TARGET gcc_${QNX_ARCH})

set(CMAKE_AR     "${QNX_HOST}/usr/bin/${QNX_ARCH}-ar"     CACHE FILEPATH "Archiver")
set(CMAKE_RANLIB "${QNX_HOST}/usr/bin/${QNX_ARCH}-ranlib" CACHE FILEPATH "Ranlib")

# qcc already knows its own sysroot ($QNX_TARGET), so CMAKE_SYSROOT is not set.
set(CMAKE_FIND_ROOT_PATH "${QNX_TARGET}" "${QNX_TARGET}/x86_64")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
