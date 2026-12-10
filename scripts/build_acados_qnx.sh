#!/usr/bin/env bash
# Cross-compile acados (with its bundled BLASFEO and HPIPM) for QNX 8.0 x86_64.
#
# Run inside WSL Ubuntu, after: source ~/qnx800/qnxsdp-env.sh
#
#   BLASFEO_TARGET=GENERIC            ./scripts/build_acados_qnx.sh   # safe default
#   BLASFEO_TARGET=X64_INTEL_HASWELL  ./scripts/build_acados_qnx.sh   # needs AVX2 in the VM (QEMU -cpu host/max)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BLASFEO_TARGET="${BLASFEO_TARGET:-GENERIC}"
HPIPM_TARGET="${HPIPM_TARGET:-GENERIC}"
BUILD="$ROOT/build/qnx-x86_64-${BLASFEO_TARGET}"
PREFIX="$ROOT/install/qnx-x86_64-${BLASFEO_TARGET}"

: "${QNX_HOST:?Run 'source ~/qnx800/qnxsdp-env.sh' first}"
"$ROOT/scripts/apply_patches.sh"

cmake -S "$ROOT/third_party/acados" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$ROOT/cmake/qnx-x86_64.cmake" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DBLASFEO_TARGET="$BLASFEO_TARGET" \
  -DHPIPM_TARGET="$HPIPM_TARGET" \
  -DACADOS_WITH_OPENMP=OFF \
  -DACADOS_WITH_QPOASES=OFF \
  -DACADOS_EXAMPLES=OFF \
  -DACADOS_UNIT_TESTS=OFF \
  -DBUILD_SHARED_LIBS=ON

cmake --build "$BUILD" -j"$(nproc)"
cmake --install "$BUILD"

echo
echo "Installed to $PREFIX"
file "$PREFIX"/lib/*.so* | head
