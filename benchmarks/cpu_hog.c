/*
 * cpu_hog: generate CPU and memory load to disturb the controller.
 *
 *   cpu_hog <threads> <seconds> [buffer_kb]
 *
 * Each thread spins at normal (non-real-time) priority, streaming through its
 * own buffer so it also pollutes caches and memory bandwidth.
 * BSD 2-Clause License.
 */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static double seconds;
static size_t buf_bytes;

static double now(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec * 1e-9;
}

static void *hog(void *arg)
{
    (void)arg;
    volatile unsigned char *buf = malloc(buf_bytes);
    unsigned long x = 1;
    double end = now() + seconds;
    while (now() < end) {
        for (size_t i = 0; i < buf_bytes; i += 64) {
            buf[i] = (unsigned char)(buf[i] + x);
            x = x * 6364136223846793005UL + 1442695040888963407UL;
        }
    }
    return NULL;
}

int main(int argc, char **argv)
{
    if (argc < 3) {
        fprintf(stderr, "usage: %s <threads> <seconds> [buffer_kb=4096]\n", argv[0]);
        return 2;
    }
    int n = atoi(argv[1]);
    seconds = atof(argv[2]);
    buf_bytes = (size_t)(argc > 3 ? atoi(argv[3]) : 4096) * 1024;
    pthread_t *t = calloc(n, sizeof *t);
    for (int i = 0; i < n; i++) pthread_create(&t[i], NULL, hog, NULL);
    for (int i = 0; i < n; i++) pthread_join(t[i], NULL);
    return 0;
}
