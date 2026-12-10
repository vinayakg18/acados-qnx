# acados-qnx

Real-time nonlinear model predictive control (NMPC) on **QNX 8.0**: a port of
[acados](https://github.com/acados/acados) together with its linear-algebra and
QP-solver backends [BLASFEO](https://github.com/giaf/blasfeo) and
[HPIPM](https://github.com/giaf/hpipm).

Built for the QNX Global Hackathon (Open-Source Contribution & Ports track).

> Status: work in progress. Sections marked TODO are filled in as the port lands.

## What this repo contains

| Path | What it is |
|---|---|
| `third_party/acados` | acados v0.6.1 as a git submodule (BLASFEO and HPIPM are its own submodules) |
| `cmake/qnx-x86_64.cmake` | CMake toolchain file that builds with QNX's `qcc` compiler |
| `scripts/build_acados_qnx.sh` | One-command cross-build of acados + BLASFEO + HPIPM for QNX |
| `patches/` | Any source changes needed for QNX (also sent upstream) |
| `examples/` | Race-car NMPC example running closed-loop on QNX (TODO) |
| `benchmarks/` | Solve-time benchmarks: QNX vs Linux, idle and under CPU load (TODO) |
| `docs/` | Setup guide and tutorial |

## Quick start

1. Set up the QNX SDK and a QEMU target: [docs/SETUP_QNX_QEMU.md](docs/SETUP_QNX_QEMU.md)
2. Get the sources:
   ```bash
   git clone --recursive <this repo>
   ```
3. Build for QNX (inside WSL/Ubuntu):
   ```bash
   source ~/qnx800/qnxsdp-env.sh
   ./scripts/build_acados_qnx.sh
   ```
4. Copy to the target and run the example: TODO

## How it uses QNX

TODO: SCHED_FIFO priorities, CPU runmask pinning, timing with `ClockCycles()` /
`clock_gettime`, and behaviour under CPU stress.

## Results

TODO: solve-time tables and plots.

## License

BSD 2-Clause (same as acados, BLASFEO and HPIPM). See [LICENSE](LICENSE).
