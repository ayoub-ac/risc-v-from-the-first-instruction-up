// soc.h - the registers of the system of Chapter 14
#pragma once
#include <stdint.h>
// [registers
// [some
#define REG(address) (*(volatile uint32_t *)(address))

#define GPIO_OUT     REG(0x10000000)
#define GPIO_IN      REG(0x10000004)
#define GPIO_SET     REG(0x10000008)
#define GPIO_CLEAR   REG(0x1000000C)

#define UART_SEND    REG(0x20000000)
#define UART_RECEIVE REG(0x20000004)
#define UART_STATUS  REG(0x20000008)
#define UART_ENABLE  REG(0x2000000C)
enum { UART_ROOM = 1, UART_SENT = 2, UART_THERE = 4,
       UART_LOST = 8, UART_BROKEN = 16 };
// ]some

#define MTIME        REG(0x30000000)
#define MTIMEH       REG(0x30000004)
#define MTIMECMP     REG(0x30000008)
#define MTIMECMPH    REG(0x3000000C)

#define SYS_ID       REG(0xF0000000)
#define SYS_HZ       REG(0xF0000004)
#define SYS_FAILED   REG(0xF0000008)
// ]registers
#define AXI(offset)  REG(0x50000000 + (offset))
