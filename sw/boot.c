// boot.c - receives a program over the UART, checks it and starts it
#include "csr.h"
#include "soc.h"
// [limits
extern volatile uint32_t app[];        // from the linker script:
extern uint32_t app_size[];            // where, and at most how much
#ifndef START_MS
#define START_MS 500                   // silence, then the old program
#define GAP_MS   100                   // the longest pause in a frame
#endif
// ]limits

static void put(char c) {
    while (!(UART_STATUS & UART_ROOM));
    UART_SEND = (uint8_t)c;
}

// [get
static uint32_t limit;                 // in clock cycles
static uint32_t crc;                   // of all bytes since 'L'

static int get(void) {                 // a byte, or -1 after the limit
    uint32_t from = csr_read(mcycle), r;
    while ((r = UART_RECEIVE) >> 31)
        if (csr_read(mcycle) - from > limit) return -1;
    UART_RECEIVE = 0;
    return (int)r;
}
// ]get

// [word
static int get_word(uint32_t *w) {     // lowest byte first
    *w = 0;
    for (int k = 0; k < 32; k += 8) {
        int c = get();
        if (c < 0) return 0;
        *w |= (uint32_t)c << k;
        crc ^= (uint32_t)c;
        for (int n = 0; n < 8; n++)
            crc = crc >> 1 ^ (crc & 1 ? 0xEDB88320u : 0);
    }
    return 1;
}
// ]word

// [load
static char load(void) {               // one frame; the answer for it
    uint32_t length, w, first = 0;
    crc = 0xFFFFFFFFu;
    if (!get_word(&length)) return 'T';
    if (!length || length & 3 || length > (uint32_t)app_size) return 'S';
    app[0] = 0;                        // the old program is gone
    for (uint32_t k = 0; k < length / 4; k++) {
        if (!get_word(&w)) return 'T';
        if (k) app[k] = w;
        else   first = w;
    }
    uint32_t sum = ~crc;
    if (!get_word(&w)) return 'T';
    if (w != sum) return 'C';
    app[0] = first;                    // now it is complete
    return 'K';
}
// ]load

// [run
static void run(void) {
    while (!(UART_STATUS & UART_SENT));
    __asm__ volatile("fence.i");       // forget instructions read before
    ((void (*)(void))app)();
}
// ]run

// [main
int main(void) {
    uint32_t ms = SYS_HZ / 1000;
    for (;;) {
        int c;
        put('>');
        limit = START_MS * ms;
        while ((c = get()) >= 0 && c != 'L');
        if (c == 'L') {
            limit = GAP_MS * ms;
            char answer = load();
            while (answer != 'K' && get() >= 0);   // skip the rest
            put(answer);
            if (answer != 'K') continue;
        }
        if (app[0]) run();
    }
}
// ]main
