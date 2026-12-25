/* soc.ld - one block RAM of 64 KB: the lower half for the program, the upper half for data and stack */
ENTRY(_start)
/* [memory */
MEMORY
{
  rom (rx)  : ORIGIN = 0x00000000, LENGTH = 32K
  ram (rwx) : ORIGIN = 0x00008000, LENGTH = 32K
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
  } > rom
  .data : {
    _data_start = .;
    *(.data .data.* .sdata .sdata.*)
    . = ALIGN(4);
    _data_end = .;
  } > ram AT > rom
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
