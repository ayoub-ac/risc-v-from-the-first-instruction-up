// monitor.c - reads and writes any address from a terminal, while the timer runs
#include "drivers.h"
#define PERIOD 1000                          // 10 us, short for the simulator

static volatile uint32_t ticks;
static uint64_t next;

// [handler
__attribute__((interrupt("machine")))
static void on_trap(void) {
    uint32_t cause = csr_read(mcause);
    if (cause == 0x80000007) {               // the timer
        next += PERIOD;
        time_alarm(next);
        ticks++;
    } else if (cause == 0x8000000B) {        // the UART
        uart_received();
    } else {                                 // a mistake of the program
        print("\ntrap %u at %08x, value %08x\n", (unsigned)cause,
              (unsigned)csr_read(mepc), (unsigned)csr_read(mtval));
        uart_finish();
        csr_write(mepc, csr_read(mepc) + 4);
    }
}
// ]handler

// [start
static void start(void) {
    csr_write(mtvec, on_trap);
    next = time_now() + PERIOD;
    time_alarm(next);
    UART_ENABLE = 1;                         // while a byte is there
    csr_set(mie, 1 << 7 | 1 << 11);          // timer and external
    csr_set(mstatus, 1 << 3);
}
// ]start

static char wait_char(void) {
    int c;
    while ((c = uart_get()) < 0);
    return (char)c;
}

// one line with a command and up to two hexadecimal numbers
static char line(uint32_t v[2]) {
    char command = 0, c;
    int n = -1;
    v[0] = v[1] = 0;
    while ((c = wait_char()) != '\n') {
        uart_put(c);
        if (c == ' ') n++;
        else if (n < 0) command = c;
        else if (n < 2) v[n] = v[n] << 4 | (uint32_t)(c <= '9' ? c - '0' : c - 'a' + 10);
    }
    uart_put('\n');
    return command;
}

int main(void) {
    start();
    print("%s, %u MHz, id %08x\n", "RV32IM", (unsigned)(SYS_HZ / 1000000), (unsigned)SYS_ID);
    for (;;) {
        uint32_t v[2];
        print("> ");
        char command = line(v);
        if (command == 'r') {
            print("%08x\n", (unsigned)REG(v[0]));
        } else if (command == 'w') {
            REG(v[0]) = v[1];
        } else if (command == 't') {         // the time of ten ticks
            uint32_t t = ticks;
            while (ticks == t);
            uint64_t from = time_now();
            while (ticks - t < 11);
            print("10 ticks in %u us\n", (unsigned)(time_now() - from + 50) / 100);
        } else if (command == 'q') {
            break;
        } else {
            print("%c?\n", command);
        }
        if (SYS_FAILED) {
            print("nobody at %08x\n", (unsigned)SYS_FAILED);
            SYS_FAILED = 0;
        }
    }
    uart_finish();
    return 0;
}
