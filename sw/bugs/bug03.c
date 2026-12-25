// bug03.c - waits until the UART has sent everything
#include "common.h"
#ifdef RIGHT
#define const volatile
#endif

// [bad
__attribute__((noinline))
static void wait_until_sent(void) {
    const uint32_t *status = (uint32_t *)0x20000008;
    while (!(*status & UART_SENT));
}
// ]bad

int main(void) {
    print("good night\n");
    wait_until_sent();
    finish();
}
