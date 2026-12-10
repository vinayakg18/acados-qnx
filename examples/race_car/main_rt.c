/*
 * Closed-loop race-car NMPC on QNX (and Linux, for comparison).
 *
 * Port of the acados race_cars example loop (examples/acados_python/race_cars/
 * main.py) to plain C, with real-time options:
 *
 *   -n <steps>    number of control steps to run            (default 2000)
 *   -P <prio>     run at SCHED_FIFO priority <prio>          (default: normal)
 *   -c <cpu>      pin the thread to CPU <cpu>                (QNX runmask / Linux affinity)
 *   -T <us>       run periodically every <us> microseconds   (default: free-running)
 *                 the model's sample time is Tf/N = 20 ms -> -T 20000
 *   -D <us>       deadline budget per step (wake-up latency + solve), default = period
 *   -r <us>       QNX only: set the system clock period (timer resolution), e.g. 100
 *   -o <file>     write per-step CSV: step,s,n,alpha,v,D,delta,dD,ddelta,status,solve_us,latency_us
 *   -q            quiet: only print the summary
 *
 * The car drives laps of the LMS track. At the end of each lap the progress
 * coordinate s is shifted back by the track length (state and warm start), so
 * the closed loop can run for as long as needed.
 *
 * BSD 2-Clause License. Based on the acados race_cars example by Daniel Kloeser
 * (Copyright (c) The acados authors).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <math.h>
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#ifdef __QNX__
#include <sys/neutrino.h>
#include <sys/syspage.h>
#endif

#include "acados/utils/math.h"
#include "acados_c/ocp_nlp_interface.h"
#include "acados_solver_race_car.h"
#include "race_car_params.h"

#define NX RACE_CAR_NX
#define NU RACE_CAR_NU
#define N  RACE_CAR_N

static double now_us(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1e6 + ts.tv_nsec * 1e-3;
}

static int cmp_double(const void *a, const void *b)
{
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static int pin_to_cpu(int cpu)
{
#ifdef __QNX__
    /* QNX: a runmask is a bitmask of CPUs this thread may run on. */
    unsigned runmask = 1u << cpu;
    if (ThreadCtl(_NTO_TCTL_RUNMASK, (void *)(uintptr_t)runmask) == -1) {
        perror("ThreadCtl(_NTO_TCTL_RUNMASK)");
        return -1;
    }
    return 0;
#else
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(cpu, &set);
    int rc = pthread_setaffinity_np(pthread_self(), sizeof(set), &set);
    if (rc) { errno = rc; perror("pthread_setaffinity_np"); return -1; }
    return 0;
#endif
}

static int set_fifo(int prio)
{
    struct sched_param sp = { .sched_priority = prio };
    int rc = pthread_setschedparam(pthread_self(), SCHED_FIFO, &sp);
    if (rc) { errno = rc; perror("pthread_setschedparam(SCHED_FIFO)"); return -1; }
    return 0;
}

static void usage(const char *p)
{
    fprintf(stderr, "usage: %s [-n steps] [-P fifo_prio] [-c cpu] [-T period_us] [-D deadline_us] [-r clock_us] [-o out.csv] [-q]\n", p);
}

int main(int argc, char **argv)
{
    int n_steps = 2000, prio = -1, cpu = -1, quiet = 0;
    long period_us = 0, deadline_us = 0, clock_us = 0;
    const char *csv_path = NULL;
    int opt;
    while ((opt = getopt(argc, argv, "n:P:c:T:D:r:o:qh")) != -1) {
        switch (opt) {
        case 'n': n_steps = atoi(optarg); break;
        case 'P': prio = atoi(optarg); break;
        case 'c': cpu = atoi(optarg); break;
        case 'T': period_us = atol(optarg); break;
        case 'D': deadline_us = atol(optarg); break;
        case 'r': clock_us = atol(optarg); break;
        case 'o': csv_path = optarg; break;
        case 'q': quiet = 1; break;
        default: usage(argv[0]); return 2;
        }
    }

    /* Real-time setup: lock memory so page faults can't stall a solve. */
    if (mlockall(MCL_CURRENT | MCL_FUTURE) != 0)
        perror("mlockall (continuing)");
#ifdef __QNX__
    struct _clockperiod old_clock;
    int clock_changed = 0;
#endif
    if (clock_us > 0) {
#ifdef __QNX__
        /* QNX timers fire on clock ticks (default 1 ms). A finer tick gives
           more precise periodic wake-ups for the control loop. */
        struct _clockperiod cp = { .nsec = clock_us * 1000, .fract = 0 };
        if (ClockPeriod(CLOCK_REALTIME, &cp, &old_clock, 0) == -1) perror("ClockPeriod");
        else clock_changed = 1;
#else
        fprintf(stderr, "-r is QNX-only, ignored\n");
#endif
    }
    if (deadline_us <= 0) deadline_us = period_us;
    if (cpu >= 0 && pin_to_cpu(cpu) != 0) return 1;
    if (prio >= 0 && set_fifo(prio) != 0) return 1;

    race_car_solver_capsule *cap = race_car_acados_create_capsule();
    if (race_car_acados_create(cap) != 0) {
        fprintf(stderr, "race_car_acados_create failed\n");
        return 1;
    }
    ocp_nlp_config *cfg = race_car_acados_get_nlp_config(cap);
    ocp_nlp_dims *dims = race_car_acados_get_nlp_dims(cap);
    ocp_nlp_in *in = race_car_acados_get_nlp_in(cap);
    ocp_nlp_out *out = race_car_acados_get_nlp_out(cap);
    ocp_nlp_solver *solver = race_car_acados_get_nlp_solver(cap);

    double x0[NX], u0[NU], x1[NX], xk[NX];
    memcpy(x0, RC_X0, sizeof x0);
    double s0 = x0[0];

    double *solve_us = calloc(n_steps, sizeof(double));
    double *latency_us = calloc(n_steps, sizeof(double));
    FILE *csv = NULL;
    if (csv_path) {
        csv = fopen(csv_path, "w");
        if (!csv) { perror(csv_path); return 1; }
        fprintf(csv, "step,s,n,alpha,v,D,delta,dD,ddelta,status,solve_us,latency_us\n");
    }
    /* Preallocate everything the loop touches before going real-time. */
    memset(solve_us, 0, n_steps * sizeof(double));
    memset(latency_us, 0, n_steps * sizeof(double));

    int n_fail = 0, n_miss = 0, laps = 0;
    double yref[8] = {0}, yref_e[6] = {0};

    struct timespec next;
    clock_gettime(CLOCK_MONOTONIC, &next);
    double t_start = now_us();

    for (int i = 0; i < n_steps; i++) {
        if (period_us > 0) {
            next.tv_nsec += (period_us % 1000000) * 1000;
            next.tv_sec += period_us / 1000000 + next.tv_nsec / 1000000000;
            next.tv_nsec %= 1000000000;
            clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL);
            struct timespec wake;
            clock_gettime(CLOCK_MONOTONIC, &wake);
            latency_us[i] = (wake.tv_sec - next.tv_sec) * 1e6 + (wake.tv_nsec - next.tv_nsec) * 1e-3;
        }

        /* Reference: progress RC_SREF_N metres along the track over the horizon. */
        double sref = s0 + RC_SREF_N;
        for (int j = 0; j < N; j++) {
            yref[0] = s0 + (sref - s0) * j / N;
            ocp_nlp_cost_model_set(cfg, dims, in, j, "yref", yref);
        }
        yref_e[0] = sref;
        ocp_nlp_cost_model_set(cfg, dims, in, N, "yref", yref_e);

        double t0 = now_us();
        int status = race_car_acados_solve(cap);
        double dt = now_us() - t0;
        solve_us[i] = dt;
        if (status != 0 && status != 2 /* max iter, normal for RTI */) n_fail++;

        ocp_nlp_out_get(cfg, dims, out, 0, "x", xk);
        ocp_nlp_out_get(cfg, dims, out, 0, "u", u0);
        ocp_nlp_out_get(cfg, dims, out, 1, "x", x1);

        if (period_us > 0 && latency_us[i] + dt > deadline_us) n_miss++;
        if (csv)
            fprintf(csv, "%d,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%d,%.2f,%.2f\n", i,
                    xk[0], xk[1], xk[2], xk[3], xk[4], xk[5], u0[0], u0[1], status, dt, latency_us[i]);

        /* Plant: as in the upstream example, apply the predicted next state. */
        memcpy(x0, x1, sizeof x0);

        /* Lap complete: shift s back by one track length (state + warm start). */
        if (x0[0] > RC_TRACK_LENGTH + 0.1) {
            laps++;
            x0[0] -= RC_TRACK_LENGTH;
            double xs[NX];
            for (int k = 0; k <= N; k++) {
                ocp_nlp_out_get(cfg, dims, out, k, "x", xs);
                xs[0] -= RC_TRACK_LENGTH;
                ocp_nlp_out_set(cfg, dims, out, in, k, "x", xs);
            }
        }
        ocp_nlp_constraints_model_set(cfg, dims, in, out, 0, "lbx", x0);
        ocp_nlp_constraints_model_set(cfg, dims, in, out, 0, "ubx", x0);
        s0 = x0[0];

        if (!quiet && i % 50 == 0)
            printf("step %5d  s=%7.3f  v=%5.2f m/s  solve=%7.1f us  status=%d\n",
                   i, xk[0], xk[3], dt, status);
    }
    double wall = now_us() - t_start;
    if (csv) fclose(csv);

    /* Summary statistics. */
    double sum = 0;
    for (int i = 0; i < n_steps; i++) sum += solve_us[i];
    double *sorted = malloc(n_steps * sizeof(double));
    memcpy(sorted, solve_us, n_steps * sizeof(double));
    qsort(sorted, n_steps, sizeof(double), cmp_double);
    double lat_max = 0;
    for (int i = 0; i < n_steps; i++) if (latency_us[i] > lat_max) lat_max = latency_us[i];
    /* Response time = wake-up latency + solve: what the plant actually sees. */
    double *resp = malloc(n_steps * sizeof(double));
    for (int i = 0; i < n_steps; i++) resp[i] = latency_us[i] + solve_us[i];
    qsort(resp, n_steps, sizeof(double), cmp_double);

#ifdef __QNX__
    const char *os = "QNX";
#else
    const char *os = "Linux";
#endif
    printf("\n=== race_car NMPC (%s, %s, N=%d) on %s ===\n", RC_NLP_SOLVER, "HPIPM", N, os);
    printf("sched     : %s prio %d, cpu %d, period %ld us\n",
           prio >= 0 ? "SCHED_FIFO" : "default", prio, cpu, period_us);
    printf("steps     : %d  (laps completed: %d, solver errors: %d)\n", n_steps, laps, n_fail);
    printf("solve [us]: min %.1f  mean %.1f  median %.1f  p99 %.1f  p99.9 %.1f  max %.1f\n",
           sorted[0], sum / n_steps, sorted[n_steps / 2], sorted[(int)(n_steps * 0.99)],
           sorted[(int)(n_steps * 0.999)], sorted[n_steps - 1]);
    if (period_us > 0) {
        printf("response  : (wake-up latency + solve) [us]: median %.1f  p99 %.1f  max %.1f\n",
               resp[n_steps / 2], resp[(int)(n_steps * 0.99)], resp[n_steps - 1]);
        printf("periodic  : wakeup latency max %.1f us, deadline %ld us missed %d / %d\n",
               lat_max, deadline_us, n_miss, n_steps);
    }
    printf("wall time : %.2f s\n", wall * 1e-6);

#ifdef __QNX__
    if (clock_changed) ClockPeriod(CLOCK_REALTIME, &old_clock, NULL, 0); /* system-wide: restore */
#endif
    race_car_acados_free(cap);
    race_car_acados_free_capsule(cap);
    free(resp); free(sorted); free(solve_us); free(latency_us);
    return n_fail ? 3 : 0;
}
