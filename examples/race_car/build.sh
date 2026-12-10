#!/usr/bin/env bash
# Build the closed-loop race-car NMPC binary from the generated solver code.
#
#   ./examples/race_car/build.sh qnx     # cross-compile with qcc (source qnxsdp-env.sh first)
#   ./examples/race_car/build.sh linux   # native build, for the Linux comparison
#
# Prerequisites: python examples/race_car/generate.py, and the acados libraries
# for that target (scripts/build_acados_qnx.sh or scripts/build_acados_linux.sh).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET="${1:-qnx}"
BLASFEO_TARGET="${BLASFEO_TARGET:-GENERIC}"
GEN="$ROOT/build/race_car_codegen"
SRC="$GEN/c_generated_code"

case "$TARGET" in
  qnx)   CC="qcc -Vgcc_ntox86_64"; PREFIX="$ROOT/install/qnx-x86_64-$BLASFEO_TARGET" ;;
  linux) CC="${CC:-gcc}";          PREFIX="$ROOT/install/linux-x86_64-$BLASFEO_TARGET" ;;
  *) echo "unknown target $TARGET (qnx|linux)"; exit 2 ;;
esac
OUT="$ROOT/build/race_car-$TARGET-$BLASFEO_TARGET"
mkdir -p "$OUT"

$CC -O2 -std=gnu99 -o "$OUT/race_car_rt" \
  "$ROOT/examples/race_car/main_rt.c" \
  "$SRC/acados_solver_race_car.c" \
  "$SRC"/Spatialbicycle_model_model/*.c \
  "$SRC"/Spatialbicycle_model_constraints/*.c \
  -I"$GEN" -I"$SRC" \
  -I"$PREFIX/include" -I"$PREFIX/include/blasfeo/include" -I"$PREFIX/include/hpipm/include" \
  -L"$PREFIX/lib" -Wl,-rpath,'$ORIGIN/lib' \
  -lacados -lhpipm -lblasfeo -lm $( [ "$TARGET" = linux ] && echo -lpthread )

# Benchmark helpers (load generator + scenario script) go in the same folder.
$CC -O2 -o "$OUT/cpu_hog" "$ROOT/benchmarks/cpu_hog.c" $( [ "$TARGET" = linux ] && echo -lpthread )
cp "$ROOT/benchmarks/bench.sh" "$OUT/"

# Bundle the shared libraries next to the binary so the folder can be copied as-is.
mkdir -p "$OUT/lib"
cp -a "$PREFIX"/lib/*.so* "$OUT/lib/"
echo "Built $OUT/race_car_rt"
