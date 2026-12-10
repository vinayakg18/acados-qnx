#!/bin/sh
# Benchmark scenarios, run ON THE TARGET (QNX or Linux) from the deployed folder:
#   cd <deploy dir> && sh bench.sh [steps] [period_us] [deadline_us] > results.txt
#
# Each scenario runs the race-car NMPC loop at the model's 20 ms sample time.
# The "deadline" is a budget for wake-up latency + solve time: the control
# output must be ready within this many microseconds of the period start.
#
#   1 idle       default priority, no pinning, no load
#   2 load       default priority, no pinning, CPU hogs on every core
#   3 load_rt    SCHED_FIFO prio 50 pinned to the last CPU, CPU hogs on every core
#                (on QNX also a 100 us clock tick, restored on exit)
#
# On Linux, scenario 3 needs root (SCHED_FIFO). POSIX sh: runs on QNX ksh too.
STEPS=${1:-1000}
PERIOD=${2:-20000}
DEADLINE=${3:-5000}
SECS=$(( STEPS * PERIOD / 1000000 + 5 ))
export LD_LIBRARY_PATH="$PWD/lib"

if [ "$(uname)" = QNX ]; then
    NCPU=$(pidin info | grep -c '^Processor')
    RT_EXTRA="-r 100"
else
    NCPU=$(nproc)
    RT_EXTRA=""
fi
LAST=$(( NCPU - 1 ))
HOGS=$(( NCPU * 2 ))

run() {  # run <name> <args...>
    name=$1; shift
    echo "### $name"
    ./race_car_rt -q -n "$STEPS" -T "$PERIOD" -D "$DEADLINE" -o "csv_$name.csv" "$@"
    echo
}

with_load() {  # with_load <name> <args...>
    ./cpu_hog "$HOGS" "$SECS" &
    HOG=$!
    sleep 1
    run "$@"
    kill $HOG 2>/dev/null; wait $HOG 2>/dev/null
}

echo "# OS: $(uname -a)"
echo "# CPUs: $NCPU  hog threads: $HOGS  steps: $STEPS  period: $PERIOD us  deadline: $DEADLINE us"
echo

run idle
with_load load
with_load load_rt -P 50 -c "$LAST" $RT_EXTRA
