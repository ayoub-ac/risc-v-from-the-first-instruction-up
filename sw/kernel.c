// kernel.c - who runs next?
#include "csr.h"
#include "drivers.h"
#include "frame.h"
#include "kernel.h"
#define TASKS   8
#define UNUSED  0xA5A5A5A5u                      // fills an empty stack

// [task
static struct {
    uint32_t *sp;                                // its saved registers
    uint32_t  wake;                              // sleeps until this tick
    int       priority;                          // 0: only if nobody else
    uint32_t *stack;
} task[TASKS];
static int tasks, now;                           // how many, who runs
// ]task
volatile uint32_t kernel_ticks;
static uint32_t period;
static uint64_t alarm;

void kernel_trap(void);
void kernel_start_first(uint32_t *sp) __attribute__((noreturn));

// [create
static void task_end(void) { for (;;) task_sleep(1000); }

void task_create(void (*start)(void), int priority,
                 uint32_t *stack, uint32_t words) {
    for (uint32_t k = 0; k < words; k++) stack[k] = UNUSED;
    uint32_t *sp = stack + words - FRAME / 4;
    for (int k = 0; k < FRAME / 4; k++) sp[k] = 0;
    sp[0] = (uint32_t)start;                     // mepc: here it begins
    sp[1] = (uint32_t)task_end;                  // ra: if it returns
    task[tasks].sp = sp;
    task[tasks].wake = 0;
    task[tasks].priority = priority;
    task[tasks++].stack = stack;
}
// ]create

// [choose
static int choose(void) {
    int best = -1, t = now;
    for (int k = 0; k < tasks; k++) {            // begin behind this one
        t = t + 1 < tasks ? t + 1 : 0;
        if ((int32_t)(kernel_ticks - task[t].wake) < 0) continue;
        if (best < 0 || task[t].priority > task[best].priority)
            best = t;
    }
    return best;                                 // idle is always awake
}
// ]choose

// [next
uint32_t *kernel_next(uint32_t *sp) {            // called by switch.S
    task[now].sp = sp;
    uint32_t cause = csr_read(mcause);
    if (cause == 0x80000007) {                   // the timer: a new tick
        alarm += period;
        time_alarm(alarm);
        kernel_ticks++;
    } else if (cause == 11) {                    // ecall: a task gives up
        sp[0] += 4;                              // continue behind it
    }
    now = choose();
    return task[now].sp;
}
// ]next

// [calls
void task_yield(void) {
    __asm__ volatile("ecall");
}

void task_sleep(uint32_t ticks) {
    task[now].wake = kernel_ticks + ticks;
    task_yield();
}
// ]calls

// [idle
static uint32_t idle_stack[64];
static void idle(void) {                         // always awake
    for (;;) __asm__ volatile("wfi");
}
// ]idle

void kernel_run(uint32_t tick_cycles) {
    task_create(idle, 0, idle_stack, 64);
    period = tick_cycles;
    csr_write(mtvec, kernel_trap);
    alarm = time_now() + period;
    time_alarm(alarm);
    csr_write(mie, 1 << 7);
    now = 0;
    kernel_start_first(task[0].sp);
}

// [lock
void lock_take(lock_t *lock) {
    for (;;) {
        csr_clear(mstatus, 1 << 3);              // nobody comes between
        uint32_t taken = *lock;
        *lock = 1;
        csr_set(mstatus, 1 << 3);
        if (!taken) return;
        task_yield();                            // let the owner finish
    }
}

void lock_give(lock_t *lock) {
    *lock = 0;
}
// ]lock

uint32_t task_unused(int t) {
    uint32_t n = 0;
    while (task[t].stack[n] == UNUSED) n++;
    return n;
}
