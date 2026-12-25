# RISC-V from the First Instruction Up — example code

Companion code for the book **RISC-V from the First Instruction Up** by Marcus Kellner: a 32-bit RISC-V processor in VHDL-2008 with five stages, forwarding, branch prediction, multiplication, division, exceptions and interrupts, and the system around it: bus, AXI4-Lite bridge, UART, timer, boot loader, instruction cache in front of an SPI flash, an instruction of its own, a small kernel and FreeRTOS.

The listings of the book come from these files, and each has the name of its file.

## What you need

- [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) on Linux or Windows with WSL. It contains GHDL, cocotb, Yosys with the GHDL plugin and SymbiYosys.
- A C compiler and zlib, because GHDL links each test as a program: `sudo apt install gcc zlib1g-dev`.
- A GCC for RISC-V (`riscv64-unknown-elf-gcc`). Vivado 2025.2 brings one along; the variable `RV_GCC` names another one.
- For some chapters, the sources of others. They are not part of this repository:

| What | Used in | Variable |
|---|---|---|
| [riscv-tests](https://github.com/riscv-software-src/riscv-tests) (with its submodule `env`) | Chapters 5 to 13 | `RV_TESTS` |
| [FreeRTOS-Kernel](https://github.com/FreeRTOS/FreeRTOS-Kernel) V11.2.0 | Chapter 19 | `RV_RTOS` |
| [riscv-formal](https://github.com/YosysHQ/riscv-formal) | Chapter 20 | `RISCV_FORMAL` |

- For the builds: Vivado (the book uses 2025.2; the free edition is enough). The tests and the proof do not need it.

No board is necessary.

## Quick start

```sh
git clone https://github.com/ayoub-ac/risc-v-from-the-first-instruction-up.git
cd risc-v-from-the-first-instruction-up
source ~/oss-cad-suite/environment

python3 tools/run.py -c core c-sort      # one program on the pipelined core, every instruction compared with the model
python3 tools/run.py -c core             # all programs
python3 tools/run.py -c board c-bearing  # the complete chip of Chapter 21 with its flash
python3 tools/sim.py                     # the tests of the single blocks
python3 tools/formal.py reg pc_fwd       # two rules of the proof; without names: all of them
python3 tools/mutants.py core            # mistakes on purpose, and who finds them

python3 tools/synth.py =core             # one build with Vivado: resources and timing
```

Some runs must fail. The programs `bug-...` belong to Chapter 22 (`tests/bugs.py` builds the processors with the mistakes).

## Layout

| Folder | What |
|---|---|
| `rtl/` | The processor (`rv_single`, `rv_core`), the system and the top files for the board. `rtl/steps/` has the versions of Chapter 11 |
| `sw/` | Programs, drivers, linker scripts, boot loader, kernel. `sw/bugs/` belongs to Chapter 22 |
| `tests/` | The model in Python (`iss.py`), the test benches, and the lists of programs (`programs.py`) and builds (`builds.py`) |
| `formal/` | The observer, the environment and our own rules for the proof |
| `tools/` | The scripts, and `load.py`, which sends a program to the boot loader |
| `results/` | What the scripts have measured for the book |

## On the Arty A7-35

`rtl/arty_top.vhd` is the small system with the boot loader (Chapter 16), and `rtl/board_top.vhd` the complete one (Chapter 21). Both have been simulated and built with Vivado, timing met. They have not been run on a board by the author. Chapter 21 describes how to switch them on step by step.

```sh
pip install pyserial
python3 tools/load.py /dev/ttyUSB1 app.bin
```

## Errata and questions

Corrections to the book are listed in this repository's [issues](https://github.com/ayoub-ac/risc-v-from-the-first-instruction-up/issues). If you find an error in the book or the code, please open an issue with the page or listing number.

## License

The code is released under the [MIT license](LICENSE).

RISC-V is a registered trademark of RISC-V International. AMD, Artix and Vivado are trademarks of Advanced Micro Devices, Inc. FreeRTOS is a trademark of Amazon Web Services, Inc. Arty is a product of Digilent. This project is independent and is not affiliated with, endorsed by, or sponsored by these companies.
