// FreeRTOSConfig.h - what FreeRTOS must know about our system
#pragma once
// [hardware
#define configMTIME_BASE_ADDRESS     0x30000000
#define configMTIMECMP_BASE_ADDRESS  0x30000008
#define configCPU_CLOCK_HZ           100000000
#ifndef configTICK_RATE_HZ
#define configTICK_RATE_HZ           1000
#endif
#define configISR_STACK_SIZE_WORDS   256
// ]hardware
// [choice
#define configUSE_PREEMPTION         1
#define configMAX_PRIORITIES         4
#define configMINIMAL_STACK_SIZE     96          // in words
#define configTOTAL_HEAP_SIZE        8192
#define configTICK_TYPE_WIDTH_IN_BITS TICK_TYPE_WIDTH_32_BITS
#define configMAX_TASK_NAME_LEN      8
#define configUSE_IDLE_HOOK          0
#define configUSE_TICK_HOOK          0
#define configCHECK_FOR_STACK_OVERFLOW 2
#define INCLUDE_vTaskDelay           1
#define INCLUDE_vTaskDelayUntil      1
#define INCLUDE_uxTaskGetStackHighWaterMark 1
// ]choice
void rtos_failed(const char *file, int line);
#define configASSERT(x) if (!(x)) rtos_failed(__FILE__, __LINE__)
