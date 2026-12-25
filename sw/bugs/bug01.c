// bug01.c - a temperature with a sign
#include "common.h"
#ifdef RIGHT
#define char signed char
#endif
static volatile uint8_t sensor[] = {4, 1, 0xFE, 0xFB};      // 4, 1, -2, -5 degrees
static int heater;
__attribute__((noinline)) static int read_sensor(int k) { return sensor[k]; }

// [bad
__attribute__((noinline))
static void check(int k) {
    char degrees = read_sensor(k);
    heater = degrees < 0;
    print("%d degrees, heater %s\n", degrees, heater ? "on" : "off");
}
// ]bad

int main(void) {
    for (int k = 0; k < 4; k++) check(k);
    finish();
}
