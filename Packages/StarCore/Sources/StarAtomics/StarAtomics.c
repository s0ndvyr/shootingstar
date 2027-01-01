#include "StarAtomics.h"

#if defined(__aarch64__)
uint64_t star_denormals_disable(void) {
    uint64_t fpcr;
    __asm__ volatile("mrs %0, fpcr" : "=r"(fpcr));
    uint64_t updated = fpcr | (1ull << 24);
    __asm__ volatile("msr fpcr, %0" : : "r"(updated));
    return fpcr;
}
void star_denormals_restore(uint64_t previous) {
    __asm__ volatile("msr fpcr, %0" : : "r"(previous));
}
#elif defined(__x86_64__)
#include <xmmintrin.h>
uint64_t star_denormals_disable(void) {
    unsigned int csr = _mm_getcsr();
    _mm_setcsr(csr | 0x8040);
    return csr;
}
void star_denormals_restore(uint64_t previous) { _mm_setcsr((unsigned int)previous); }
#else
uint64_t star_denormals_disable(void) { return 0; }
void star_denormals_restore(uint64_t previous) { (void)previous; }
#endif
