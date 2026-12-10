#!/usr/bin/env bash
# Run the benchmark scenarios natively on Linux. SUDO=sudo for the SCHED_FIFO scenario.
cd "$(dirname "$0")/.."
T=X64_INTEL_HASWELL
mkdir -p results
cd build/race_car-linux-$T
SUDO=${SUDO:-}
$SUDO sh bench.sh 1500 20000 5000 2>&1 | tee ../../results/linux-wsl-$T.txt
for f in csv_*.csv; do cp "$f" "../../results/linux-wsl-$T-$(basename $f .csv | sed s/csv_//).csv"; done
