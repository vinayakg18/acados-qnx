#!/usr/bin/env bash
# Cross-compile HPIPM's getting-started OCP QP example for QNX: a quick
# check that BLASFEO + HPIPM run correctly on the target.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PREFIX="${PREFIX:-$ROOT/install/qnx-x86_64-GENERIC}"
EX="$ROOT/third_party/acados/external/hpipm/examples/c"
OUT="$ROOT/build/smoke_hpipm"
mkdir -p "$OUT"
qcc -Vgcc_ntox86_64 -O2 -o "$OUT/hpipm_ocp_qp" \
  "$EX/example_d_ocp_qp.c" "$EX/data/getting_started_data.c" \
  -I"$PREFIX/include/blasfeo/include" -I"$PREFIX/include/hpipm/include" \
  -L"$PREFIX/lib" -lhpipm -lblasfeo -lm
echo "Built $OUT/hpipm_ocp_qp"
