// rtos.c - the tasks of Chapter 19 with FreeRTOS: priorities, a queue and exact periods
#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"
#include "drivers.h"

// [tasks
static QueueHandle_t results;                    // primes to report

static void light(void *unused) {                // priority 3
    (void)unused;
    TickType_t last = xTaskGetTickCount();
    for (int on = 1;; on ^= 1) {
        if (on) GPIO_SET = 1; else GPIO_CLEAR = 1;
        vTaskDelayUntil(&last, 2);               // two ticks after last
    }
}

static void primes(void *unused) {               // priority 1
    (void)unused;
    for (uint32_t n = 1000;; n++) {
        uint32_t d = 2;
        while (d * d <= n && n % d) d++;
        if (d * d > n) xQueueSend(results, &n, portMAX_DELAY);
    }
}

static void report(void *unused) {               // priority 2
    (void)unused;
    uint32_t p;
    for (int k = 0; k < 6; k++) {
        xQueueReceive(results, &p, portMAX_DELAY);
        print("tick %u: %u is prime\n",
              (unsigned)xTaskGetTickCount(), (unsigned)p);
    }
// ]tasks
    print("unused words of my stack: %u\n", (unsigned)uxTaskGetStackHighWaterMark(NULL));
    uart_finish();
    REG(0x40000000) = 1;
    for (;;);
}

void rtos_failed(const char *file, int line) {
    print("\n%s, line %d\n", file, line);
    uart_finish();
    REG(0x40000000) = 3;
    for (;;);
}
void vApplicationStackOverflowHook(TaskHandle_t t, char *name) {
    (void)t;
    rtos_failed(name, 0);
}

// [main
extern void freertos_risc_v_trap_handler(void);

int main(void) {
    csr_write(mtvec, freertos_risc_v_trap_handler);
    results = xQueueCreate(4, sizeof(uint32_t));
    xTaskCreate(light,  "light",  128, NULL, 3, NULL);
    xTaskCreate(report, "report", 192, NULL, 2, NULL);
    xTaskCreate(primes, "primes", 128, NULL, 1, NULL);
    vTaskStartScheduler();                       // never returns
}
// ]main
