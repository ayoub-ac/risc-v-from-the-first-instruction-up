// print.c - a small printf
#include <stdarg.h>
#include <stdint.h>
void uart_put(char c);

// [number
static void number(uint32_t v, uint32_t base, int minus,
                   int width, char fill) {
    char text[10];                           // 2^32 has ten digits
    int n = 0;
    do {
        text[n++] = "0123456789abcdef"[v % base];
        v /= base;
    } while (v);
    if (minus && fill == '0') uart_put('-');
    for (int k = n + minus; k < width; k++) uart_put(fill);
    if (minus && fill == ' ') uart_put('-');
    while (n) uart_put(text[--n]);
}
// ]number

// [print
void print(const char *f, ...) {
    va_list args;
    va_start(args, f);
    for (; *f; f++) {
        if (*f != '%') {
            uart_put(*f);
            continue;
        }
        char fill = *++f == '0' ? '0' : ' ';
        int width = 0;
        while (*f >= '0' && *f <= '9') width = 10 * width + *f++ - '0';
        if (*f == 'd') {
            int32_t v = va_arg(args, int32_t);
            number(v < 0 ? -(uint32_t)v : (uint32_t)v, 10, v < 0,
                   width, fill);
        } else if (*f == 'u' || *f == 'x') {
            number(va_arg(args, uint32_t), *f == 'u' ? 10 : 16, 0,
                   width, fill);
        } else if (*f == 's') {
            for (const char *s = va_arg(args, const char *); *s; s++)
                uart_put(*s);
        } else if (*f == 'c') {
            uart_put((char)va_arg(args, int));
        } else {
            uart_put(*f);                    // %% and everything unknown
        }
    }
    va_end(args);
}
// ]print
