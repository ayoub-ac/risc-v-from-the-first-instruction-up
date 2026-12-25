// csr.h - the control registers from C
#pragma once
#include <stdint.h>
// [csr
#define csr_read(r) ({ uint32_t v; \
    __asm__ volatile("csrr %0, " #r : "=r"(v)); v; })
#define csr_write(r, v) \
    __asm__ volatile("csrw " #r ", %0" :: "r"((uint32_t)(v)) : "memory")
#define csr_set(r, v) \
    __asm__ volatile("csrs " #r ", %0" :: "r"((uint32_t)(v)) : "memory")
#define csr_clear(r, v) \
    __asm__ volatile("csrc " #r ", %0" :: "r"((uint32_t)(v)) : "memory")
// ]csr
