// bug06.c - the main program and the handler use different LEDs
#include "common.h"
static volatile uint32_t ticks;
static uint64_t next;

// [bad
__attribute__((interrupt("machine")))
static void on_timer(void) {
    next += 1000;
    time_alarm(next);
    if (ticks++ % 2) GPIO_OUT = GPIO_OUT & ~8u;     // LED 3 blinks
    else             GPIO_OUT = GPIO_OUT | 8;
}

static void busy(int on) {                          // LED 0
    if (on) GPIO_OUT = GPIO_OUT | 1;
    else    GPIO_OUT = GPIO_OUT & ~1u;
}
// ]bad
__attribute__((interrupt("machine")))
static void on_timer_right(void) {
    next += 1000;
    time_alarm(next);
    if (ticks++ % 2) GPIO_CLEAR = 8;
    else             GPIO_SET = 8;
}

int main(void) {
    uint32_t wrong = 0, looked = 0, last = 0;
    csr_write(mtvec, on_timer);
#ifdef RIGHT
    csr_write(mtvec, on_timer_right);
#endif
    next = time_now() + 1000;
    time_alarm(next);
    csr_set(mie, 1 << 7);
    csr_set(mstatus, 1 << 3);
    while (ticks < 200) {
#ifdef RIGHT
        GPIO_SET = 1; GPIO_CLEAR = 1;
        (void)busy;
#else
        busy(1);
        busy(0);
#endif
        csr_clear(mstatus, 1 << 3);
        uint32_t t = ticks, led = GPIO_OUT >> 3 & 1;
        csr_set(mstatus, 1 << 3);
        if (t != last) { looked++; wrong += led != (t & 1); last = t; }
    }
    csr_clear(mie, 1 << 7);
    print("LED 3 was wrong after %u of %u ticks\n", (unsigned)wrong, (unsigned)looked);
    finish();
}
