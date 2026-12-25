// bug12.c - reads a number out of a message
#include "common.h"
// kind (1 byte), number (4 bytes), check (1 byte)
static uint8_t message[8] __attribute__((aligned(4))) = {0x11, 0x39, 0x30, 0, 0, 0x7A};

__attribute__((noipa))                            // as if it were in another file
// [bad
static uint32_t get_number(const uint8_t *m) {
    return *(const uint32_t *)(m + 1);
}
// ]bad

__attribute__((interrupt("machine")))
static void on_trap(void) {
    print("trap %u at %08x, value %08x\n", (unsigned)csr_read(mcause), (unsigned)csr_read(mepc), (unsigned)csr_read(mtval));
    finish();
}

int main(void) {
    csr_write(mtvec, on_trap);
#ifdef RIGHT
    (void)get_number;
    uint32_t n = (uint32_t)message[1] | (uint32_t)message[2] << 8 | (uint32_t)message[3] << 16 | (uint32_t)message[4] << 24;
#else
    uint32_t n = get_number(message);
#endif
    print("number %u\n", (unsigned)n);
    finish();
}
