// uart.c - sending with a question, receiving with an interrupt
#include "drivers.h"

// [send
void uart_put(char c) {
    while (!(UART_STATUS & UART_ROOM));
    UART_SEND = (uint8_t)c;
}

void uart_finish(void) {
    while (!(UART_STATUS & UART_SENT));
}
// ]send

// [receive
#define SIZE 64                              // a power of two
static volatile uint8_t ring[SIZE];
static volatile uint32_t in, out;            // both only grow

void uart_received(void) {                   // called by the handler
    uint32_t r;
    while (!((r = UART_RECEIVE) >> 31)) {
        UART_RECEIVE = 0;                    // take it out of the FIFO
        if (in - out < SIZE)
            ring[in++ % SIZE] = (uint8_t)r;
    }
}

int uart_get(void) {                         // called by the program
    if (in == out) return -1;
    return ring[out++ % SIZE];
}
// ]receive
