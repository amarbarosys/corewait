#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
__attribute__((noinline)) uint64_t up(uint64_t s){ return s*3+1; }
__attribute__((noinline)) uint64_t down(uint64_t s){ return s^(s>>3); }
__attribute__((noinline)) uint64_t short_k(uint64_t n){ uint64_t x=88172645463325252ull, s=1; for(uint64_t i=0;i<n;i++){ x^=x<<13; x^=x>>7; x^=x<<17; if(x&1) s=up(s); else s=down(s);} return s; }
int main(int c, char **v){ printf("%lu\n", (unsigned long)short_k(c>1?strtoull(v[1],0,10):200000)); return 0; }
