// bearing.c - listens to a motor and looks for a damaged bearing: the program of Chapter 21
#include "drivers.h"
#include "kernel.h"
#ifndef TICK
#define TICK 100000                              // 1 ms
#endif
#ifdef TABLES_IN_RAM
#define TABLE static                             // copied by start.S
#else
#define TABLE static const                       // stays in the flash
#endif
#include "patterns.h"
#define BLOCK  32                                // samples in one tick
#define WINDOW 128                               // samples in one frame

// [shared
static int8_t sound[2][WINDOW] __attribute__((aligned(4)));
static volatile uint32_t filled;                 // written by listen
static volatile uint32_t done;                   // written by compare
static volatile struct { uint32_t frame, kind, percent, cycles; } result;
static volatile uint32_t lost;                   // frames nobody looked at
// ]shared

// [sensor
static uint32_t noise = 1;
static int8_t sensor(uint32_t t) {               // instead of a microphone
    static const uint8_t damage[] = {1, 9, 3, 0};
    uint32_t kind = damage[t / WINDOW % 4], at = t % WINDOW - 24;
    noise ^= noise << 13; noise ^= noise >> 17; noise ^= noise << 5;
    int v = (int)(noise % 41) - 20;
    if (kind < KINDS && at < LENGTH) v += pattern[kind][at];
    return (int8_t)v;
}
// ]sensor

// [dot
__attribute__((noinline))
static int32_t dot(const int8_t *a, const int8_t *b) {
    int32_t sum = 0;
#ifdef OWN
    const uint32_t *p = (const uint32_t *)a, *q = (const uint32_t *)b;
    for (int i = 0; i < LENGTH; i += 4) {
        int32_t r;
        __asm__(".insn r 0x0B, 0, 0, %0, %1, %2"
                : "=r"(r) : "r"(*p++), "r"(*q++));
        sum += r;
    }
#else
    for (int i = 0; i < LENGTH; i++) sum += a[i] * b[i];
#endif
    return sum;
}
// ]dot

// [listen
static void listen(void) {                       // priority 3
    for (uint32_t t = 0;;) {
        int8_t *to = sound[t / WINDOW & 1] + t % WINDOW;
        for (int k = 0; k < BLOCK; k++) *to++ = sensor(t++);
        GPIO_OUT = t / BLOCK & 1;                // the light
        if (t % WINDOW == 0) {
            if (filled != done) lost++;          // still busy
            filled++;
        }
        task_sleep(1);
    }
}
// ]listen

// [compare
static void compare(void) {                      // priority 1
    for (;;) {
        while (done == filled) task_sleep(1);
        uint32_t frame = filled, best = 0, kind = 0;
        uint32_t start = csr_read(mcycle);
        const int8_t *s = sound[(frame - 1) & 1];
        for (uint32_t k = 0; k < KINDS; k++) {
            int32_t whole = dot(pattern[k], pattern[k]);
            for (int at = 0; at <= WINDOW - LENGTH; at += 4) {
                int32_t v = dot(pattern[k], s + at) * 100 / whole;
                if (v > (int32_t)best) { best = (uint32_t)v; kind = k; }
            }
        }
        result.kind = kind;
        result.percent = best;
        result.cycles = csr_read(mcycle) - start;
        result.frame = frame;                    // now it is complete
        done = frame;
    }
}
// ]compare

// [report
static void report(void) {                       // priority 2
    for (uint32_t seen = 0; seen < FRAMES;) {
        while (result.frame == seen) task_sleep(1);
        seen = result.frame;
        print("frame %u: ", (unsigned)seen);
        if (result.percent < 70) print("good");
        else print("%s, %u %%", name[result.kind], (unsigned)result.percent);
        print(" (%u cycles)\n", (unsigned)result.cycles);
    }
// ]report
    print("%u frames lost\n", (unsigned)lost);
    uart_finish();
    REG(0x40000000) = 1;                         // the end of the simulation
    for (;;) task_sleep(1000);
}

static uint32_t stack_listen[128], stack_compare[128], stack_report[160];
int main(void) {
    task_create(listen, 3, stack_listen, 128);
    task_create(report, 2, stack_report, 160);
    task_create(compare, 1, stack_compare, 128);
    kernel_run(TICK);
}
