// volatile.c - the same loop with and without one word
#include "drivers.h"

// [plain
#define STATUS_PLAIN (*(uint32_t *)0x20000008)

__attribute__((noinline, used))
void wait_plain(void) {
    while (!(STATUS_PLAIN & UART_SENT));
}

__attribute__((noinline, used))
void wait_volatile(void) {
    while (!(UART_STATUS & UART_SENT));
}
// ]plain

int main(void) {
    uart_put('v');
    wait_volatile();
    return 0;
}
