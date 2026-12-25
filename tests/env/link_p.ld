OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS
{
  . = 0x00000000;
  .text.init : { *(.text.init) }
  . = ALIGN(0x1000);
  .text   : { *(.text .text.*) }
  . = ALIGN(0x1000);
  .data   : { *(.data .data.* .rodata .rodata.* .sdata .sdata.*) }
  .bss    : { *(.bss .bss.*) }
  _end = .;
  /DISCARD/ : { *(.note.*) *(.comment) *(.riscv.attributes) }
  .tohost 0x40000000 (NOLOAD) : { *(.tohost) }
}
