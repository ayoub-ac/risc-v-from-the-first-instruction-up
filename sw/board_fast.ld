/* board_fast.ld - board.ld with some functions in the RAM (Chapter 21); needs -ffunction-sections */
ENTRY(_start)
/* [memory */
MEMORY
{
  flash (rx)  : ORIGIN = 0x80300000, LENGTH = 1M
  ram   (rwx) : ORIGIN = 0x00001000, LENGTH = 60K
}
/* ]memory */
/* [sections */
SECTIONS
{
  .start : { *(.text.start) } > flash      /* the first instruction */
  .data : {
    _data_start = .;
/* [fast */
    *(.text.dot .text.compare)             /* calculated again and again */
    *(.text.switch .text.kernel_next .text.choose .text.time_alarm)
/* ]fast */
    . = ALIGN(4);
    *(.data .data.* .sdata .sdata.*)
    . = ALIGN(4);
    _data_end = .;
  } > ram AT > flash
  _data_load = LOADADDR(.data);
  .text : {
    *(.text .text.*)
    *(.rodata .rodata.* .srodata .srodata.*)
    . = ALIGN(4);
  } > flash
  .bss (NOLOAD) : {
    _bss_start = .;
    *(.bss .bss.* .sbss .sbss.* COMMON)
    . = ALIGN(4);
    _bss_end = .;
  } > ram
  _stack_top = ORIGIN(ram) + LENGTH(ram);
  /DISCARD/ : {
    *(.note.*) *(.comment) *(.riscv.attributes) *(.eh_frame*)
  }
}
/* ]sections */
