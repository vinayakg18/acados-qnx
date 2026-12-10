#!/usr/bin/env bash
# Native build of acados (with BLASFEO and HPIPM) for the Linux host, used as the comparison baseline.
#
# Run inside WSL Ubuntu (no QNX environment needed).
#
#   BLASFEO_TARGET=GENERIC            ./scripts/build_acados_linux.sh   # safe default
#   BLASFEO_TARGET=X64_INTEL_HASWELL  ./scripts/build_acados_linux.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BLASFEO_TARGET="${BLASFEO_TARGET:-GENERIC}"
HPIPM_TARGET="${HPIPM_TARGET:-GENERIC}"
BUILD="$ROOT/build/linux-x86_64-${BLASFEO_TARGET}"
PREFIX="$ROOT/install/linux-x86_64-${BLASFEO_TARGET}"


cmake -S "$ROOT/third_party/acados" -B "$BUILD" \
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
