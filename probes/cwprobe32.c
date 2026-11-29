// cwprobe32 chase|stream|fmachain|branchy|busy [--n MB] [--go FILE]: probes/cwprobe.mojo for 32-bit ARM (Fire TV Stick, armv8l).
// Mojo has no ARM32 backend ("No available targets are compatible with triple armv7a-..."), so this C twin keeps the same
// five kernels, the same names (chase_k, stream_k, ...), the same arguments and the same output line; corewait builds it
// with the NDK (corewait build firestick).
#include <arm_neon.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define RUN_NS 500000000LL
#define NOINLINE __attribute__((noinline))

NOINLINE static uint64_t chase_k(const uint64_t *a, uint64_t start, long steps) {
    uint64_t p = start;
    for (long i = 0; i < steps; i++) p = a[p];
    return p;
}

NOINLINE static uint64_t stream_k(const uint64_t *a, long words) {
    uint64x2_t s0 = vdupq_n_u64(0), s1 = s0, s2 = s0, s3 = s0;
    for (long i = 0; i < words; i += 16) {
        s0 = vaddq_u64(s0, vld1q_u64(a + i));
        s1 = vaddq_u64(s1, vld1q_u64(a + i + 2));
        s2 = vaddq_u64(s2, vld1q_u64(a + i + 4));
        s3 = vaddq_u64(s3, vld1q_u64(a + i + 6));
        s0 = vaddq_u64(s0, vld1q_u64(a + i + 8));
        s1 = vaddq_u64(s1, vld1q_u64(a + i + 10));
        s2 = vaddq_u64(s2, vld1q_u64(a + i + 12));
        s3 = vaddq_u64(s3, vld1q_u64(a + i + 14));
    }
    uint64x2_t s = vaddq_u64(vaddq_u64(s0, s1), vaddq_u64(s2, s3));
    return vgetq_lane_u64(s, 0) + vgetq_lane_u64(s, 1);
}

NOINLINE static double fmachain_k(double x0, long steps) {
    double x = x0;
    for (long i = 0; i < steps; i++) x = x * 1.0000001 + 1e-9;
    return x;
}

NOINLINE static uint64_t up(uint64_t s) { return s * 3 + 1; }
NOINLINE static uint64_t down(uint64_t s) { return s ^ (s >> 3); }

NOINLINE static uint64_t branchy_k(const uint64_t *a, long words, uint64_t s0) {
    uint64_t s = s0;
    for (long i = 0; i < words; i++) s = (a[i] & 1) ? up(s) : down(s);
    return s;
}

NOINLINE static uint64_t busy_k(const uint64_t *a, long steps) {
    volatile const uint64_t *v = a;
    uint64_t s0 = 0, s1 = 0, s2 = 0, s3 = 0;
    for (long i = 0; i < steps; i++) {  // four sums, each carried by one add; volatile loads and four different ops keep it scalar
        long j = (i & 127) << 2;
        uint64_t x0 = v[j], x1 = v[j + 1];
        s0 += x0 ^ (x0 >> 11);
        s1 += x1 ^ (x1 >> 7);
        s2 += v[j + 2] * 5;
        s3 += v[j + 3] << 3;
    }
    return s0 + s1 + s2 + s3;
}

NOINLINE static void fill_k(uint64_t *p, long words, int chase) {
    uint64_t x = 88172645463325252ULL;
    for (long i = 0; i < words; i++) {
        if (chase) p[i] = ((uint64_t) i * 6364136223846793005ULL + 1442695040888963407ULL) & (uint64_t) (words - 1);
        else { x ^= x << 13; x ^= x >> 7; x ^= x << 17; p[i] = x; }  // xorshift64
    }
}

static int64_t now_ns(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return (int64_t) t.tv_sec * 1000000000LL + t.tv_nsec;
}

int main(int argc, char **argv) {
    const char *mode = argc > 1 ? argv[1] : "";
    int branchy = !strcmp(mode, "branchy"), stream = !strcmp(mode, "stream"), chase = !strcmp(mode, "chase"), fma = !strcmp(mode, "fmachain"), busy = !strcmp(mode, "busy");
    if (!branchy && !stream && !chase && !fma && !busy) { puts("usage: cwprobe chase|stream|fmachain|branchy|busy [--n MB] [--go FILE]"); return 0; }
    long mb = branchy || fma || busy ? 1 : 256;
    const char *go = NULL;
    for (int i = 2; i < argc - 1; i++) {
        if (!strcmp(argv[i], "--n")) mb = atol(argv[i + 1]);
        else if (!strcmp(argv[i], "--go")) go = argv[i + 1];  // wait until this file exists, so concurrent copies overlap (corewait bw)
    }
    long words = mb * (1L << 17);
    uint64_t *a = aligned_alloc(64, (size_t) words * 8);
    if (!a) { fprintf(stderr, "FAIL alloc: %ld MB\n", mb); return 1; }
    fill_k(a, words, chase);
    long steps = 0; uint64_t acc = 0;
    while (go && access(go, F_OK) != 0) ;
    int64_t t0 = now_ns(), dt = 0;
    while (dt < RUN_NS) {
        if (chase) { acc = chase_k(a, acc, 1L << 20); steps += 1L << 20; }
        else if (stream) { acc += stream_k(a, words); steps += words * 8; }
        else if (fma) { acc += (uint64_t) fmachain_k((double) (acc & 7), 1L << 24); steps += 1L << 24; }
        else if (busy) { acc += busy_k(a, 1L << 24); steps += 1L << 24; }
        else { acc = branchy_k(a, words, acc); steps += words; }
        dt = now_ns() - t0;
    }
    double s = (double) dt / 1e9;
    printf("%s mb %ld steps %ld s %g check %d %s %g\n", mode, mb, steps, s, (int) (acc & 1), stream ? "GBps" : "Msteps/s",
           (double) steps / s / (stream ? 1e9 : 1e6));
    free(a);
    return 0;
}
