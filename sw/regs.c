// regs.c - asks every register of the system whether it does what it should. The result is the number of the first wrong answer.
#include "soc.h"
#define CHECK(x) do { n++; if (!(x)) return n; } while (0)

int main(void) {
    int n = 0;
    // GPIO: the test bench leads outputs 3 to 0 back to inputs 7 to 4; inputs 3 to 0 are 5
    GPIO_OUT = 0x0A;
    CHECK(GPIO_OUT == 0x0A);
    CHECK(GPIO_IN == 0xA5);
    GPIO_SET = 0x05;
    GPIO_CLEAR = 0x0A;
    CHECK(GPIO_OUT == 0x05);
    *(volatile uint8_t *)&GPIO_OUT = 0xFF;                 // a byte: nothing happens
    CHECK(GPIO_OUT == 0x05);
    // the timer
    uint32_t a = MTIME, b = MTIME;
    CHECK(b - a < 20 && b != a);
    MTIME = 0xFFFFFFF0;
    while (!MTIMEH);
    CHECK(MTIMEH == 1 && MTIME < 100);
    CHECK(MTIMECMP == 0xFFFFFFFF && MTIMECMPH == 0xFFFFFFFF);
    // the system itself
    CHECK(SYS_ID == 0x52563031);
    CHECK(SYS_HZ == 100000000);
    CHECK(SYS_FAILED == 0);
    CHECK(REG(0x60000004) == 0);                           // nobody lives there
    CHECK(REG(0x70000000) == 0);
    CHECK(SYS_FAILED == 0x60000004);
    SYS_FAILED = 0;
    CHECK(SYS_FAILED == 0);
    // the registers of volume 1 behind AXI4-Lite
    CHECK(AXI(0) == 0xF19A0001);
    AXI(8) = 0x11223344;
    ((volatile uint8_t *)&AXI(8))[1] = 0xEE;               // here a byte is a byte
    ((volatile uint16_t *)&AXI(8))[1] = 0xCAFE;
    CHECK(AXI(8) == 0xCAFEEE44);
    CHECK(AXI(4) == 0);
    CHECK(SYS_FAILED == 0);
    // the UART
    CHECK(UART_STATUS == 3);
    CHECK(UART_RECEIVE >> 31);
    for (const char *s = "registers"; *s; s++) UART_SEND = (uint8_t)*s;
    CHECK(UART_STATUS == 1);
    while (!(UART_STATUS & UART_SENT));
    __asm__ volatile("sw %0, 0(%1); sw %0, 0(%2)"          // the first store keeps the bus busy, the second one must arrive once
                     :: "r"('!'), "r"(&AXI(4)), "r"(&UART_SEND) : "memory");
    CHECK(AXI(4) == '!');
    while (!(UART_STATUS & UART_SENT));
    return 0;
}
