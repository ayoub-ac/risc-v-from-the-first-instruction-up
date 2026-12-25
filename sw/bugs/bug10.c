// bug10.c - a motor with a limit for its speed
#include "common.h"
// [bad
static volatile uint32_t limit = 3000;        // rpm
static volatile uint32_t starts;

static void start_motor(uint32_t speed) {
    if (speed > limit) speed = limit;
    print("start %u with %u rpm\n", (unsigned)++starts, (unsigned)speed);
}
// ]bad

int main(void) {
    start_motor(1500);
    start_motor(4000);
    finish();
}
