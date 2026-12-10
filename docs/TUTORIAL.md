# Codelab: Real-time optimal control on QNX 8.0 with acados

**Time:** about 90 minutes · **Level:** beginner to QNX, some C and Linux shell
· **Hardware:** none, just an x86_64 PC (Windows with WSL2, or Linux)

In this codelab you'll take an open-source optimisation library written for
Linux, build it for QNX, and use it to drive a simulated race car in real time.
Along the way you'll learn the QNX features that make that controller reliable
when the CPU is busy.

## What you'll learn

- How to set up QNX SDP 8.0 and boot a QNX virtual machine with `mkqnximage`
- How to cross-compile a CMake project for QNX with `qcc`, and how to diagnose
  the usual porting problems
- How to generate an embedded C solver with acados and run it on QNX
- How to use `SCHED_FIFO`, runmasks, `ClockPeriod()` and `clock_nanosleep()`
  to make a control loop meet its deadlines under load

## What you'll build

```
  PC (WSL Ubuntu)                                 QNX 8.0 VM (QEMU/KVM)
 ┌──────────────────────────────┐   scp/ssh   ┌────────────────────────────┐
 │ Python: describe the problem │ ──────────► │ race_car_rt                │
 │ acados → generates C solver  │             │  every 20 ms:              │
 │ qcc → cross-compile          │             │   read state → solve NMPC  │
 └──────────────────────────────┘             │   → apply steering/throttle│
                                              └────────────────────────────┘
```

**NMPC** (nonlinear model predictive control) means that at every control step
the computer solves a small optimisation problem: "what are the best throttle
and steering inputs for the next second, given the car's physics and the track
limits?" It applies the first input, then solves again 20 ms later. The answer
has to be ready on time every time, which is why the operating system matters.

---

## Step 1: Install QNX and boot a QNX VM (20 min)

Follow [SETUP_QNX_QEMU.md](SETUP_QNX_QEMU.md). The short version, inside WSL Ubuntu:

```bash
sudo apt install -y build-essential cmake git python3-venv qemu-system-x86 \
     libvirt-daemon-system libvirt-clients bridge-utils net-tools dnsmasq
# install QNX SDP 8.0 to ~/qnx800 with QNX Software Center (free non-commercial license)
source ~/qnx800/qnxsdp-env.sh
ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519      # if you don't have a key yet
mkdir -p ~/qnxvm && cd ~/qnxvm
mkqnximage --type=qemu --arch=x86_64 --cpu=4 --ram=2G \
           --ip=192.168.122.200 --ssh-ident=$HOME/.ssh/id_ed25519.pub --run
```

**Checkpoint:** in a second terminal, `ssh root@192.168.122.200 uname -a` prints
`QNX ... 8.0.0 ... x86_64`.

> **Tip:** the window running `mkqnximage --run` *is* the QNX console (`#`
> prompt). Run Linux commands in a different window. To quit QEMU, press
> **Ctrl+A**, release, then press **X**.

> **Gotcha:** if `ifconfig` in QNX shows only a `169.254.x.x` address, DHCP
> didn't answer. A static `--ip=` (as above) avoids the problem.

## Step 2: Get the code (5 min)

```bash
git clone --recursive https://github.com/<you>/acados-qnx.git
cd acados-qnx
```

acados is a git submodule pinned to v0.6.1. BLASFEO (linear algebra) and HPIPM
(the quadratic-program solver) are its own submodules.

## Step 3: Cross-compile acados for QNX (15 min)

QNX's compiler driver is `qcc`. `-Vgcc_ntox86_64` selects GCC targeting QNX
Neutrino on x86_64. To make CMake use it, we give CMake a *toolchain file*:

```cmake
# cmake/qnx-x86_64.cmake (excerpt)
set(CMAKE_SYSTEM_NAME QNX)
set(CMAKE_SYSTEM_PROCESSOR x86_64)
set(CMAKE_C_COMPILER   "$ENV{QNX_HOST}/usr/bin/qcc")
set(CMAKE_C_COMPILER_TARGET gcc_ntox86_64)
set(CMAKE_FIND_ROOT_PATH "$ENV{QNX_TARGET}" "$ENV{QNX_TARGET}/x86_64")
```

Build the portable version first:

```bash
source ~/qnx800/qnxsdp-env.sh
./scripts/build_acados_qnx.sh            # BLASFEO_TARGET=GENERIC
```

That works out of the box. Now try the fast AVX2 kernels:

```bash
BLASFEO_TARGET=X64_INTEL_HASWELL HPIPM_TARGET=AVX ./scripts/build_acados_qnx.sh
```

The script applies two small patches first. Here's what goes wrong without
them, because these are the classic QNX porting problems:

**Problem 1: "inlining failed in call to always_inline '_mm256_load_pd': target
specific option mismatch".** The AVX code was compiled *without* `-mavx2 -mfma`.
BLASFEO's CMakeLists only adds those flags inside
`if(CMAKE_C_COMPILER_ID MATCHES "GNU" OR ... "Clang")`. CMake identifies `qcc`
as **`QCC`**, so the flags were silently skipped (`-O2 -fPIC` too).

```diff
-if(CMAKE_C_COMPILER_ID MATCHES "GNU" OR CMAKE_C_COMPILER_ID MATCHES "Clang")
+if(CMAKE_C_COMPILER_ID MATCHES "GNU" OR CMAKE_C_COMPILER_ID MATCHES "Clang" OR CMAKE_C_COMPILER_ID MATCHES "QCC")
```

> **Lesson:** when porting, grep the build system for `COMPILER_ID`,
> `CMAKE_SYSTEM_NAME`, `__linux__` and `__APPLE__`. QNX is often simply missing
> from a list.

**Problem 2: "no such instruction: `prologue'" in `kernel_dpack_lib4.S`.**
BLASFEO's assembly kernels define their function prologue/epilogue macros per OS
(`OS_LINUX`, `OS_MAC`, `OS_WINDOWS`). QNX on x86_64 uses ELF objects and the
System V calling convention, exactly like Linux. So the fix is to select the
Linux variant for QNX:

```diff
-if(CMAKE_SYSTEM_NAME MATCHES "Linux")
+if(CMAKE_SYSTEM_NAME MATCHES "Linux" OR CMAKE_SYSTEM_NAME MATCHES "QNX")
 	set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -DOS_LINUX")
```

**Checkpoint:** `file install/qnx-x86_64-X64_INTEL_HASWELL/lib/libacados.so` shows
an x86-64 shared object, and `ntox86_64-readelf -d` lists `libc.so.6` (QNX's libc).

## Step 4: Generate the race-car solver (10 min)

acados' Python interface describes the optimal-control problem and *generates*
a self-contained C solver. We reuse the upstream `race_cars` example (a
bicycle model on a small race track) and only change it to emit code instead of
compiling on the host:

```bash
./scripts/setup_host_python.sh
source ~/.venvs/acados-qnx/bin/activate
python examples/race_car/generate.py
```

You'll get `build/race_car_codegen/c_generated_code/` with
`acados_solver_race_car.{c,h}` (the solver API), the CasADi-generated model
functions, and `race_car_params.h` (horizon, track length, initial state).

## Step 5: Write the real-time control loop (15 min)

[`examples/race_car/main_rt.c`](../examples/race_car/main_rt.c) is the
controller. Its core loop is short:

```c
for (int i = 0; i < n_steps; i++) {
    next += period;                                   // absolute time: no drift
    clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL);

    set_reference_along_track(s0);                    // yref for each stage
    status = race_car_acados_solve(capsule);          // SQP-RTI + HPIPM
    ocp_nlp_out_get(..., 0, "u", u0);                 // optimal input now
    ocp_nlp_out_get(..., 1, "x", x1);                 // predicted next state
    set_initial_state(x1);                            // close the loop
}
```

The QNX-specific part is the setup *before* the loop:

```c
mlockall(MCL_CURRENT | MCL_FUTURE);                  // no page faults later

ThreadCtl(_NTO_TCTL_RUNMASK, (void *)(1u << cpu));   // runmask: only run on <cpu>

struct sched_param sp = { .sched_priority = 50 };
pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp);  // preempt normal work

struct _clockperiod cp = { .nsec = 100000 };         // 100 µs timer tick
ClockPeriod(CLOCK_REALTIME, &cp, &old, 0);           // (default is 1 ms)
```

What each one does, in plain terms:

- **`SCHED_FIFO` priority 50:** whenever the controller is ready to run, it runs.
  Normal programs (priority 10 on QNX) have to wait.
- **Runmask:** a bitmask of the CPUs a thread may use. Keeping the controller on
  one core keeps its data in that core's cache.
- **`ClockPeriod`:** QNX timers fire on clock ticks. A 100 µs tick means the
  20 ms wake-up happens close to on time, not up to 1 ms late.
- **`clock_nanosleep(TIMER_ABSTIME)`:** sleeps *until* a moment, not *for* a
  duration, so small delays don't accumulate.

Build, copy and run it:

```bash
BLASFEO_TARGET=X64_INTEL_HASWELL ./examples/race_car/build.sh qnx
./scripts/deploy.sh build/race_car-qnx-X64_INTEL_HASWELL root@192.168.122.200 /data/home/root/race_car
ssh root@192.168.122.200
cd /data/home/root/race_car && export LD_LIBRARY_PATH=$PWD/lib
./race_car_rt -n 500 -T 20000
```

**Checkpoint:** you see `laps completed: 1` and `solver errors: 0`, and the solve
times are around 1–2 ms.

## Step 6: Prove it under load (15 min)

A controller that works on an idle machine is easy. Let's add load:
`cpu_hog` starts two busy threads per CPU that also stream through memory.

```sh
# on QNX
./cpu_hog 8 40 &
./race_car_rt -q -n 1500 -T 20000 -D 5000                     # normal priority
./cpu_hog 8 40 &
./race_car_rt -q -n 1500 -T 20000 -D 5000 -P 50 -c 3 -r 100   # real-time
```

`-D 5000` counts a *deadline miss* when the output isn't ready within 5 ms of
the period start. Our results:

| | p99 response | deadline misses |
|---|---|---|
| Normal priority, under load | 16.7 ms | 1500 / 1500 |
| `SCHED_FIFO` + runmask + 100 µs tick, under load | 3.7 ms | 1 / 1500 |

![Response time under load](../results/timeline.png)

Or run the whole suite and plot it: `benchmarks/run_qnx.sh`, then
`python benchmarks/plot.py`.

## Step 7: Where to go next

- **Real hardware:** build for `aarch64le` (Raspberry Pi 4/5 with QNX 8.0). Copy
  the toolchain file, set `QNX_ARCH ntoaarch64le` and
  `BLASFEO_TARGET=ARMV8A_ARM_CORTEX_A76` (Pi 5) or `ARMV8A_ARM_CORTEX_A57`
  (closest match for the Pi 4's Cortex-A72). This is untested so far.
- **Separate plant and controller:** run the vehicle simulation as its own QNX
  process and exchange state and inputs with QNX message passing
  (`MsgSend`/`MsgReceive`), so priorities are inherited across the call.
- **Adaptive partitioning:** reserve a guaranteed CPU budget for the controller.

## Summary

You ported a Linux optimisation stack to QNX 8.0 with a toolchain file and two
one-line build fixes. You generated an embedded NMPC solver and ran it as a
50 Hz control loop. QNX's scheduling primitives then kept it on time while the
CPU was saturated.
