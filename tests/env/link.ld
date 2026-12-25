OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS
{
  . = 0x00000000;
  .text   : { *(.text.init) *(.text .text.*) }
  . = ALIGN(16);
  .data   : { *(.data .data.* .rodata .rodata.* .sdata .sdata.*) }
  .bss    : { *(.bss .bss.* .sbss .sbss.* COMMON) }
  _end = .;
  /DISCARD/ : { *(.note.*) *(.comment) *(.riscv.attributes) }
}
