// tasks.c - three tasks: a light that changes every two ticks, a long calculation, and a report
#include "drivers.h"
#include "kernel.h"
#define TICK 5000                                // 50 us, short for the simulator

// [tasks
static uint32_t stack_light[96], stack_primes[96], stack_report[128];
static volatile uint32_t found;                  // written by primes only

static void light(void) {                        // must be on time
    for (;;) {
        GPIO_SET = 1;
        task_sleep(2);
        GPIO_CLEAR = 1;
        task_sleep(2);
    }
}

static void primes(void) {                       // never waits
    for (uint32_t n = 2;; n++) {
        uint32_t d = 2;
        while (d * d <= n && n % d) d++;
        if (d * d > n) found++;
    }
}

static void report(void) {                       // now and then
    for (int k = 0; k < 4; k++) {
        task_sleep(6);
        print("tick %u: %u primes\n", (unsigned)kernel_ticks,
              (unsigned)found);
    }
// ]tasks
    for (int t = 0; t < 3; t++)
        print("task %d: %u words of its stack are unused\n", t, (unsigned)task_unused(t));
    uart_finish();
    REG(0x40000000) = 1;                         // the end of the simulation
    for (;;);
}

#ifdef IN_TURN                                   // the first version of the chapter
#define PRIORITY(p) 0
#else
#define PRIORITY(p) (p)
#endif

int main(void) {
    task_create(light, PRIORITY(3), stack_light, 96);
    task_create(primes, PRIORITY(1), stack_primes, 96);
    task_create(report, PRIORITY(2), stack_report, 128);
    kernel_run(TICK);
}
