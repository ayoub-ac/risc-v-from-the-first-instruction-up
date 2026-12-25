// kernel.h - a small kernel: tasks with their own stacks, changed by the timer
#pragma once
#include <stdint.h>

void task_create(void (*start)(void), int priority, uint32_t *stack, uint32_t words);
void kernel_run(uint32_t tick_cycles);   // starts the tasks, never returns
void task_yield(void);                   // let the others run
void task_sleep(uint32_t ticks);         // ... and wake me later
uint32_t task_unused(int task);          // words of its stack never used
extern volatile uint32_t kernel_ticks;

typedef volatile uint32_t lock_t;        // 0: free
void lock_take(lock_t *lock);
void lock_give(lock_t *lock);
