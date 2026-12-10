# acados-qnx

**Real-time nonlinear model predictive control (NMPC) on QNX 8.0.**
This repo ports [acados](https://github.com/acados/acados) and its two numerical
back-ends, [BLASFEO](https://github.com/giaf/blasfeo) (linear algebra) and
[HPIPM](https://github.com/giaf/hpipm) (QP solver), to QNX SDP 8.0. It then runs
acados' race-car example as a 50 Hz closed-loop controller on a QNX target.

Built for the QNX Global Hackathon, Open-Source Contribution & Ports track.

![Race car driven by acados on QNX](results/track.png)

## Highlights

- **acados v0.6.1 + BLASFEO + HPIPM build for QNX 8.0 (x86_64)** with `qcc`,
  including BLASFEO's hand-written AVX2/FMA assembly kernels.
- **Two small portability fixes** were needed (see [patches/](patches/)). Both
  libraries only passed their optimisation and ISA flags (`-O2 -fPIC -mavx2 -mfma`)
  to GCC and Clang, not to QNX's `QCC` compiler, and BLASFEO's assembly kernels
  did not recognise QNX as an ELF/System V platform.
- **Closed-loop race car on QNX**: the controller laps the track with an
  SQP-RTI solver, horizon N = 50, every 20 ms.
- **Under heavy CPU load, QNX's `SCHED_FIFO` + runmask keeps the controller on
  time**: 1 of 1,500 steps missed a 5 ms deadline, on par with Linux under the
  same 4-CPU budget. At default priority under the same load, every step missed it.

## Results

Race-car NMPC, 20 ms period, 1,500 control steps per scenario. The *response
time* is wake-up latency plus solve time: how long after the start of a period
the control output is ready. The deadline is 5 ms. "Load" means two busy
threads per CPU that also stream through memory (`benchmarks/cpu_hog.c`).
BLASFEO uses the `X64_INTEL_HASWELL` (AVX2) kernels.

Both systems get the same budget: 4 CPUs (QNX: a 4-vCPU VM; Linux: confined
with `taskset -c 0-3`) and 8 hog threads.

| Scenario | QNX: p99 response | QNX: missed | Linux: p99 response | Linux: missed |
|---|---|---|---|---|
| Idle, default priority | 5.2 ms | 24 / 1500 | 6.5 ms | 230 / 1500 |
| CPU load, default priority | 16.7 ms | 1500 / 1500 | 8.7 ms | 119 / 1500 |
| CPU load, `SCHED_FIFO` 50 + pinned CPU | **3.7 ms** | **1 / 1500** | 3.1 ms | 2 / 1500 |

What this shows:

- **With real-time configuration, the acados controller on QNX meets its
  deadline under full CPU load** (1 miss in 1,500). That's on par with Linux,
  even though QNX here runs one virtualisation layer deeper (WSL2, then KVM, then QNX).
- **On QNX, priorities are not optional.** At the default priority (10) the
  controller round-robins with the hogs at the same priority, so it waits
  behind them and misses every deadline. Linux's CFS fair-share scheduler hides
  this at default priority. QNX instead gives you strict, predictable priority
  semantics, so the fix is explicit: `SCHED_FIFO` + runmask.
- Idle runs miss more often than loaded real-time runs on both systems. When a
  virtual CPU sits idle, the hypervisor lets it sleep, and waking it costs
  time. Pinning plus real-time priority avoids that.

An earlier Linux run with load on **all 16** host CPUs (which also starves the
Windows host under WSL2) missed 1397 / 1500 even at `SCHED_FIFO`. That's not a
fair comparison, but the logs are kept in `results/linux-wsl-X64_INTEL_HASWELL*`.
![Response time distribution](results/response_cdf.png)
![QNX under load](results/timeline.png)

Solve time alone (free-running, pinned CPU, no load):

| BLASFEO build | QNX mean | Linux mean |
|---|---|---|
| `GENERIC` (portable C) | 1.72 ms | 1.67 ms |
| `X64_INTEL_HASWELL` (AVX2) | 1.16 ms | 1.09 ms |

**Test setup:** a Windows 11 laptop. QNX 8.0 runs in QEMU/KVM with 4 vCPUs,
*inside* WSL2. Linux is the WSL2 kernel (6.6, `PREEMPT_DYNAMIC`, not
`PREEMPT_RT`). QNX is therefore nested one virtualisation layer
deeper than Linux, and the idle-case wake-up jitter comes mostly from the
virtual machine, not from QNX. Raw logs and per-step CSVs are in [results/](results/).

## How it uses QNX

| QNX feature | Where | Why |
|---|---|---|
| `qcc` / QNX SDP 8.0 toolchain | [cmake/qnx-x86_64.cmake](cmake/qnx-x86_64.cmake) | Cross-compile acados, BLASFEO and HPIPM |
| `SCHED_FIFO` priorities | `main_rt.c` (`-P`) | The controller preempts all normal-priority work |
| Runmask (`ThreadCtl(_NTO_TCTL_RUNMASK)`) | `main_rt.c` (`-c`) | Pin the controller to one CPU, which keeps its caches warm |
| `ClockPeriod()` | `main_rt.c` (`-r`) | Raise timer resolution from 1 ms to 100 µs for precise periodic wake-ups |
| `clock_nanosleep(TIMER_ABSTIME)` | `main_rt.c` (`-T`) | Drift-free fixed-rate control loop |
| `mlockall()` | `main_rt.c` | No page faults inside the loop |
| `mkqnximage` + QEMU | [docs/SETUP_QNX_QEMU.md](docs/SETUP_QNX_QEMU.md) | QNX target without hardware |

## Repository layout

| Path | What it is |
|---|---|
| `third_party/acados` | acados v0.6.1 (git submodule; BLASFEO and HPIPM are its submodules) |
| `patches/` | QNX portability fixes for BLASFEO and HPIPM, applied automatically |
| `cmake/qnx-x86_64.cmake` | CMake toolchain file for QNX 8.0 x86_64 |
| `scripts/` | build acados for QNX and Linux, apply patches, deploy to the target, host Python setup |
| `examples/race_car/` | solver code generation (`generate.py`), real-time C loop (`main_rt.c`), build script |
| `benchmarks/` | load generator, scenario script, runners, plotting |
| `results/` | benchmark logs, CSVs, plots |
| `docs/` | QNX + QEMU setup guide, [codelab tutorial](docs/TUTORIAL.md) |

## Build and run

Everything runs in **WSL2 Ubuntu** (or native Linux) on an x86_64 PC.

1. **Set up QNX SDP 8.0 and a QEMU target.** Follow
   [docs/SETUP_QNX_QEMU.md](docs/SETUP_QNX_QEMU.md). A free non-commercial license
   is available at <https://www.qnx.com/getqnx>.

2. **Get the sources:**
   ```bash
   git clone --recursive https://github.com/<you>/acados-qnx.git
   cd acados-qnx
   ```

3. **Cross-compile acados + BLASFEO + HPIPM for QNX** (patches are applied automatically):
   ```bash
   source ~/qnx800/qnxsdp-env.sh
   BLASFEO_TARGET=X64_INTEL_HASWELL HPIPM_TARGET=AVX ./scripts/build_acados_qnx.sh
   # portable fallback: ./scripts/build_acados_qnx.sh   (GENERIC)
   ```

4. **Generate the race-car solver** (Python on the host, C code out):
   ```bash
   ./scripts/setup_host_python.sh
   source ~/.venvs/acados-qnx/bin/activate
   python examples/race_car/generate.py
   ```

5. **Build, deploy and run on QNX:**
   ```bash
   BLASFEO_TARGET=X64_INTEL_HASWELL ./examples/race_car/build.sh qnx
   ./scripts/deploy.sh build/race_car-qnx-X64_INTEL_HASWELL root@<qnx-ip> /data/home/root/race_car
   ssh root@<qnx-ip>
   # on QNX:
   cd /data/home/root/race_car
   export LD_LIBRARY_PATH=$PWD/lib
   ./race_car_rt -n 1500 -T 20000 -P 50 -c 3 -r 100
   ```

6. **Benchmarks:** `benchmarks/run_qnx.sh` and `SUDO=sudo benchmarks/run_linux.sh`,
   then `python benchmarks/plot.py`.

### `race_car_rt` options

| Option | Meaning |
|---|---|
| `-n <steps>` | number of control steps (default 2000) |
| `-T <us>` | run periodically every `<us>` µs (the model's sample time is 20000) |
| `-D <us>` | deadline budget per step (default: the period) |
| `-P <prio>` | `SCHED_FIFO` priority |
| `-c <cpu>` | pin to CPU (QNX runmask / Linux affinity) |
| `-r <us>` | QNX only: system clock period (restored on exit) |
| `-o <file>` | per-step CSV: state, input, status, solve and latency times |
| `-q` | print only the summary |

## Credits and license

- acados, BLASFEO and HPIPM are by their respective authors, all under the
  BSD 2-Clause license. The race-car model and OCP formulation come from the
  acados `race_cars` example by Daniel Kloeser.
- This repository is licensed under the **BSD 2-Clause License**. See [LICENSE](LICENSE).
