#!/usr/bin/env python3
"""Plot benchmark CSVs from results/ (run on the host, in the acados-qnx venv).

    python benchmarks/plot.py            # writes results/*.png

Figures:
  response_cdf.png   response time (wake-up latency + solve) per scenario, QNX vs Linux
  timeline.png       response time over the run, QNX load vs load_rt
  track.png          the car's path on the track from a QNX run
"""
import glob
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
RES = os.path.join(ROOT, "results")
TARGET = "X64_INTEL_HASWELL"
DEADLINE_MS = 5.0

SCEN = [("idle", "idle"), ("load", "CPU load"), ("load_rt", "CPU load + SCHED_FIFO + runmask")]
COLORS = {"idle": "#7f7f7f", "load": "#d62728", "load_rt": "#1f77b4"}


def load(os_name, scen):
    path = os.path.join(RES, f"{os_name}-{TARGET}-{scen}.csv")
    if not os.path.exists(path):
        return None
    return np.genfromtxt(path, delimiter=",", names=True)


def response_ms(d):
    return (d["solve_us"] + d["latency_us"]) / 1000.0


def cdf_plot():
    fig, axes = plt.subplots(1, 2, figsize=(11, 4), sharey=True)
    for ax, (os_name, title) in zip(axes, [("qnx", "QNX 8.0 (QEMU/KVM, 4 vCPUs)"), ("linux-wsl-cpus0-3", "Linux (WSL2, confined to 4 CPUs)")]):
        for scen, label in SCEN:
            d = load(os_name, scen)
            if d is None:
                continue
            r = np.sort(response_ms(d))
            miss = int((r > DEADLINE_MS).sum())
            ax.plot(r, np.arange(1, len(r) + 1) / len(r), color=COLORS[scen],
                    label=f"{label} ({miss}/{len(r)} missed)")
        ax.axvline(DEADLINE_MS, color="k", ls="--", lw=1)
        ax.set_xscale("log")
        ax.set_xlabel("response time: wake-up latency + solve [ms]")
        ax.set_title(title)
        ax.grid(alpha=0.3, which="both")
        ax.legend(fontsize=8, loc="lower right")
    axes[0].set_ylabel("fraction of control steps")
    fig.suptitle(f"Race-car NMPC, 20 ms period, {DEADLINE_MS:g} ms deadline (dashed)")
    fig.tight_layout()
    out = os.path.join(RES, "response_cdf.png")
    fig.savefig(out, dpi=150)
    print("wrote", out)


def timeline_plot():
    fig, ax = plt.subplots(figsize=(11, 3.5))
    for scen, label in SCEN[1:]:
        d = load("qnx", scen)
        if d is None:
            continue
        ax.plot(d["step"] * 0.02, response_ms(d), lw=0.8, color=COLORS[scen], label=label)
    ax.axhline(DEADLINE_MS, color="k", ls="--", lw=1, label="deadline")
    ax.set_xlabel("time [s]")
    ax.set_ylabel("response [ms]")
    ax.set_title("QNX under CPU load: normal priority vs SCHED_FIFO + runmask")
    ax.grid(alpha=0.3)
    ax.legend(fontsize=8)
    fig.tight_layout()
    out = os.path.join(RES, "timeline.png")
    fig.savefig(out, dpi=150)
    print("wrote", out)


def track_plot():
    d = load("qnx", "load_rt")
    if d is None:
        return
    sys.path.insert(0, os.path.join(ROOT, "third_party", "acados", "examples", "acados_python", "race_cars"))
    cwd = os.getcwd()
    os.chdir(sys.path[0])
    from tracks.readDataFcn import getTrack
    sref, xref, yref, psiref, _ = getTrack("LMS_Track.txt")
    os.chdir(cwd)
    s = np.mod(d["s"], sref[-1])
    n = d["n"]
    x = np.interp(s, sref, xref) - n * np.sin(np.interp(s, sref, psiref))
    y = np.interp(s, sref, yref) + n * np.cos(np.interp(s, sref, psiref))
    fig, ax = plt.subplots(figsize=(6, 6))
    w = 0.12  # half track width used for the drawing only
    for sign in (-1, 1):
        ax.plot(xref - sign * w * np.sin(psiref), yref + sign * w * np.cos(psiref), "k", lw=1)
    sc = ax.scatter(x, y, c=d["v"], s=4, cmap="viridis")
    fig.colorbar(sc, ax=ax, label="speed [m/s]")
    ax.set_aspect("equal")
    ax.set_title("acados NMPC on QNX, under CPU load", fontsize=10)
    ax.set_xlabel("x [m]")
    ax.set_ylabel("y [m]")
    fig.tight_layout()
    out = os.path.join(RES, "track.png")
    fig.savefig(out, dpi=150)
    print("wrote", out)


if __name__ == "__main__":
    cdf_plot()
    timeline_plot()
    track_plot()
