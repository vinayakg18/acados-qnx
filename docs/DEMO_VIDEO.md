# Demo video plan (under 3 minutes)

Record with OBS Studio (free) or the Xbox Game Bar (Win+Alt+R), at 1080p.
Use a large terminal font (18 pt or more).

| Time | Shot | Say (roughly) |
|---|---|---|
| 0:00–0:15 | Title card, then `results/track.png` | "acados is a fast optimal-control library used in robotics and automotive. I ported it, with BLASFEO and HPIPM, to QNX 8.0." |
| 0:15–0:40 | Terminal: `./scripts/build_acados_qnx.sh` with `BLASFEO_TARGET=X64_INTEL_HASWELL` (sped up), then `file .../libacados.so` | "It cross-compiles with qcc through a CMake toolchain file. Two small fixes were needed: both libraries ignored QNX's compiler ID, and BLASFEO's assembly didn't recognise QNX." Flash `patches/blasfeo-qnx.patch`. |
| 0:40–1:00 | `python examples/race_car/generate.py`, then `build.sh qnx`, `deploy.sh` | "acados generates a C solver for a race car on the host. I cross-compile it and copy it to the QNX target." |
| 1:00–1:25 | Two panes: QNX console booted, then ssh: `./race_car_rt -n 500 -T 20000` printing steps | "Here it runs on QNX as a 50 Hz controller: every 20 ms it solves a nonlinear optimisation and drives the car around the track." |
| 1:25–2:10 | Start `./cpu_hog 8 40 &`, run at normal priority (misses climb), then with `-P 50 -c 3 -r 100` (≈0 misses) | "Now I saturate every CPU. At normal priority every deadline is missed. With SCHED_FIFO, a runmask and a 100 µs clock period, it misses just 1 in 1,500." |
| 2:10–2:40 | `results/response_cdf.png`, then `results/timeline.png` | "With the same 4-CPU budget, Linux at real-time priority misses 2. So QNX matches Linux here even running nested inside a VM, and its strict priorities make the real-time behaviour explicit and predictable." |
| 2:40–2:55 | README on GitHub, `docs/TUTORIAL.md` | "Everything is open source under BSD-2, with a step-by-step codelab." |

Tips:

- Pre-build everything. Record the build once and speed it up 4–8× in the edit.
- Keep the QNX console visible in one pane to show it's really QNX (`uname -a`).
- No music is needed. Clear narration matters more.
