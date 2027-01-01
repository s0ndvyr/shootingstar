// Minimal lock-free primitives shared between the UI and the real-time audio thread.
// Swift's own Synchronization module needs iOS 18; these work on every deployment target.
#ifndef STAR_ATOMICS_H
#define STAR_ATOMICS_H

#include <stdatomic.h>
#include <stdint.h>
#include <string.h>

typedef struct { _Atomic(uint64_t) value; } star_atomic_u64;
typedef struct { _Atomic(uint32_t) value; } star_atomic_u32;

static inline void star_u64_init(star_atomic_u64 *a, uint64_t v) { atomic_init(&a->value, v); }
static inline uint64_t star_u64_load(star_atomic_u64 *a) { return atomic_load_explicit(&a->value, memory_order_acquire); }
static inline void star_u64_store(star_atomic_u64 *a, uint64_t v) { atomic_store_explicit(&a->value, v, memory_order_release); }
static inline uint64_t star_u64_add(star_atomic_u64 *a, uint64_t v) { return atomic_fetch_add_explicit(&a->value, v, memory_order_acq_rel); }

static inline void star_u32_init(star_atomic_u32 *a, uint32_t v) { atomic_init(&a->value, v); }
static inline uint32_t star_u32_load(star_atomic_u32 *a) { return atomic_load_explicit(&a->value, memory_order_acquire); }
static inline void star_u32_store(star_atomic_u32 *a, uint32_t v) { atomic_store_explicit(&a->value, v, memory_order_release); }
static inline uint32_t star_u32_exchange(star_atomic_u32 *a, uint32_t v) { return atomic_exchange_explicit(&a->value, v, memory_order_acq_rel); }

static inline float star_f32_load(star_atomic_u32 *a) {
    uint32_t bits = atomic_load_explicit(&a->value, memory_order_relaxed);
    float f; memcpy(&f, &bits, 4); return f;
}
static inline void star_f32_store(star_atomic_u32 *a, float f) {
    uint32_t bits; memcpy(&bits, &f, 4);
    atomic_store_explicit(&a->value, bits, memory_order_relaxed);
}

// Flushes denormals to zero for the calling thread; returns the previous control word.
uint64_t star_denormals_disable(void);
void star_denormals_restore(uint64_t previous);

#endif
