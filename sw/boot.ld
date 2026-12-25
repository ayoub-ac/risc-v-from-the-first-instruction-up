/* boot.ld - the boot loader: 2 KB at address 0, variables and stack in the last KB */
ENTRY(_start)
/* [memory */
MEMORY
{
  rom (rx)  : ORIGIN = 0x00000000, LENGTH = 2K
  ram (rwx) : ORIGIN = 0x0000FC00, LENGTH = 1K
}
/* the place for the program that is loaded */
app      = ORIGIN(rom) + LENGTH(rom);
app_size = ORIGIN(ram) - app;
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
