// Fixture for `corewait lines`: two static inline kernels called from one noinline function.
// build: clang -O2 -g -fdebug-prefix-map=$PWD=. kernel.c -o kernel      (the table needs 512 MB)
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#define WORDS (1UL << 26)
#define INLINE static inline __attribute__((always_inline))

INLINE uint64_t chase(const uint64_t *t, uint64_t p, long n) {
    for (long i = 0; i < n; i++)
        p = t[p]; /* HOT-MEM */
    return p;
}

INLINE uint64_t flip(const uint8_t *r, long n, uint64_t s) {
    for (long i = 0; i < n; i++)
        if (r[i] & 1) { s = s * 3 + 1; __asm__ volatile(""); } else { s ^= s >> 3; __asm__ volatile(""); } /* HOT-BRANCH */
    return s;
}

__attribute__((noinline)) static uint64_t work(const uint64_t *t, const uint8_t *r, uint64_t acc) {
    uint64_t p = chase(t, acc & (WORDS - 1), 1L << 20);
    return flip(r, 1L << 24, p ^ acc);
}

__attribute__((noinline)) static void fill(uint64_t *t, uint8_t *r) {
    uint64_t x = 88172645463325252ULL;
    for (uint64_t i = 0; i < WORDS; i++) t[i] = (i * 6364136223846793005ULL + 1442695040888963407ULL) & (WORDS - 1);  // one full cycle
    for (long i = 0; i < (1L << 24); i++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; r[i] = (uint8_t) x; }
}

static int64_t now_ns(void) { struct timespec s; clock_gettime(CLOCK_MONOTONIC, &s); return (int64_t) s.tv_sec * 1000000000LL + s.tv_nsec; }

int main(void) {
    uint64_t *t = malloc(WORDS * 8); uint8_t *r = malloc(1L << 24);
    if (!t || !r) { fprintf(stderr, "FAIL alloc\n"); return 1; }
    fill(t, r);
    uint64_t acc = 0; int64_t t0 = now_ns();
    while (now_ns() - t0 < 500000000LL) acc = work(t, r, acc);
    printf("check %d\n", (int) (acc & 1));
    return 0;
}
