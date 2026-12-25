// mixed.c - two tasks write to the same UART, without and with a lock
#include "drivers.h"
#include "kernel.h"

static uint32_t stack_a[128], stack_b[128], stack_c[128];
static lock_t uart_lock;
static volatile int careful, finished;

// [say
static void say(const char *text) {
    if (careful) lock_take(&uart_lock);
    print("%s\n", text);
    if (careful) lock_give(&uart_lock);
}
// ]say

static void a(void) { for (int k = 0; k < 3; k++) say("the motor is running"); finished++; }
static void b(void) { for (int k = 0; k < 3; k++) say("temperature: 48 degrees"); finished++; }
static void c(void) {
    while (finished < 2) task_sleep(1);
    uart_finish();
    REG(0x40000000) = 1;
    for (;;);
}

int main(void) {
#ifdef LOCK
    careful = 1;
#endif
    task_create(a, 1, stack_a, 128);
    task_create(b, 1, stack_b, 128);
    task_create(c, 1, stack_c, 128);
    kernel_run(6000);
}
