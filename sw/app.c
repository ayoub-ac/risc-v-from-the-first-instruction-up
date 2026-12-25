// app.c - a small program for the boot loader
#include "soc.h"
static int count = 3;                  // lies in .data

static void put(const char *s) {
    for (; *s; s++) {
        while (!(UART_STATUS & UART_ROOM));
        UART_SEND = (uint8_t)*s;
    }
}

int main(void) {
    char text[] = "0 ";
    put("\nloaded: ");
    for (; count; count--) {
        text[0] = (char)('0' + count);
        put(text);
    }
    put("go\n");
    while (!(UART_STATUS & UART_SENT));
    return 0;
}
