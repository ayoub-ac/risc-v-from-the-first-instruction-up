/* flash.ld - a program that stays in the flash, 3 MB behind its beginning (before it lies the bitstream) */
ENTRY(_start)
/* [memory */
MEMORY
{
  flash (rx)  : ORIGIN = 0x80300000, LENGTH = 1M
  ram   (rwx) : ORIGIN = 0x00000400, LENGTH = 63K
}
/* ]memory */
/* [sections */
SECTIONS
{
  .text : {
    *(.text.start)                    /* the first instruction */
    *(.text .text.*)
    *(.rodata .rodata.* .srodata .srodata.*)
    . = ALIGN(4);
  } > flash
  .data : {
    _data_start = .;
    *(.fast)                          /* functions for the RAM */
    *(.data .data.* .sdata .sdata.*)
    . = ALIGN(4);
    _data_end = .;
  } > ram AT > flash
  _data_load = LOADADDR(.data);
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
