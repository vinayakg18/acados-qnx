#!/usr/bin/env bash
# Build, deploy and run the benchmark scenarios on the QNX VM; results go to results/.
# Needs: source ~/qnx800/qnxsdp-env.sh is done inside; VM reachable at $H.
set -e
cd "$(dirname "$0")/.."
source ~/qnx800/qnxsdp-env.sh >/dev/null
T=X64_INTEL_HASWELL
BLASFEO_TARGET=$T bash examples/race_car/build.sh qnx | tail -3
BLASFEO_TARGET=$T bash examples/race_car/build.sh linux >/dev/null
H=root@192.168.122.200
O=(-o LogLevel=ERROR)
D=/data/home/root/rc-$T
bash scripts/deploy.sh build/race_car-qnx-$T $H $D >/dev/null
mkdir -p results
ssh "${O[@]}" $H "cd $D && sh bench.sh 1500 20000 5000" | tee results/qnx-$T.txt
scp "${O[@]}" -q "$H:$D/csv_*.csv" results/ 2>/dev/null && for f in results/csv_*.csv; do mv "$f" "results/qnx-$T-$(basename $f .csv | sed s/csv_//).csv"; done
ls results
