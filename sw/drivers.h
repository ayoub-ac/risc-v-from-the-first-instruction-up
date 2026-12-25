// drivers.h - what a program may use of the UART, the timer and the printer
#pragma once
#include "csr.h"
#include "soc.h"

// uart.c
void uart_put(char c);              // waits while the FIFO is full
int uart_get(void);                 // a received character, or -1
void uart_finish(void);             // waits until the last bit has gone
void uart_received(void);           // for the handler

// timer.c
uint64_t time_now(void);            // clock cycles since the reset
void time_alarm(uint64_t when);     // an interrupt at this time

// print.c: %d %u %x %c %s %%, with a width and leading zeros
__attribute__((format(printf, 1, 2)))
void print(const char *format, ...);
