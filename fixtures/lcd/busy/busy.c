#include <stdint.h>
#include <stdio.h>
__attribute__((noinline)) uint64_t busy_k(uint64_t n){ uint64_t s0=0,s1=0,s2=0,s3=0; for(uint64_t i=0;i<n;i+=4){ s0+=__builtin_popcountll(i*0x9E3779B97F4A7C15ull); s1+=__builtin_popcountll((i+1)*0xBF58476D1CE4E5B9ull); s2+=__builtin_popcountll((i+2)*0x94D049BB133111EBull); s3+=__builtin_popcountll((i+3)*0xD6E8FEB86659FD93ull);} return s0+s1+s2+s3; }
int main(){ printf("%lu\n", (unsigned long)busy_k(3000000000ull)); return 0; }
