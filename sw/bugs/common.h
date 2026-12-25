// common.h - for the programs of Chapter 22: -DRIGHT builds the corrected version
#pragma once
#include "drivers.h"
static inline void finish(void) { uart_finish(); REG(0x40000000) = 1; for (;;); }
