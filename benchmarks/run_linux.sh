#!/usr/bin/env bash
# Run the benchmark scenarios natively on Linux. SUDO=sudo for the SCHED_FIFO scenario.
# BENCH_CPUS=0-3 confines the run to 4 CPUs (fair match for the 4-vCPU QNX VM).
cd "$(dirname "$0")/.."
T=X64_INTEL_HASWELL
mkdir -p results
cd build/race_car-linux-$T
SUDO=${SUDO:-}
cp ../../benchmarks/bench.sh .   # always use the latest scenario script
$SUDO env BENCH_CPUS="${BENCH_CPUS:-}" sh bench.sh 1500 20000 5000 2>&1 | tee ../../results/linux-wsl${BENCH_CPUS:+-cpus$BENCH_CPUS}-$T.txt
for f in csv_*.csv; do cp "$f" "../../results/linux-wsl${BENCH_CPUS:+-cpus$BENCH_CPUS}-$T-$(basename $f .csv | sed s/csv_//).csv"; done
