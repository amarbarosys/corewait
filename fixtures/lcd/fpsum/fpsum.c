#include <stdint.h>
#include <stdio.h>
__attribute__((noinline)) double fpsum_k(const double *a, long n, long reps){ double s=0; for(long r=0;r<reps;r++) for(long i=0;i<n;i++) s += a[i]; return s; }
int main(){ static double a[1024]; for(int i=0;i<1024;i++) a[i]=i*0.5; printf("%f\n", fpsum_k(a,1024,1500000)); return 0; }
