"""programs.py - the cores and the programs that run on them."""
PIPE = ["rv_pkg", "rv_muldiv", "rv_csr", "rv_alu", "rv_single", "rv_core"]
X = ["rv_dot", "rv_corex"]                                                                       # the core with its own instruction (Chapter 18)
SOC = ["rv_pkg", "rv_muldiv", "rv_csr", "rv_alu", "rv_core", *X, "rv_axil", "mem_sync", "sync_bit", "fifo", "uart_tx", "uart_rx", "rv_gpio", "rv_timer", "rv_uart",
       "rv_sys", "axi_regs", "rv_soc", "flash_read", "rv_flash", "rv_socf", "socf_top", "board_top"]
# caches of Chapter 17: lines and words in a line, as powers of 2
CACHES = {"socf": (6, 3), "socf-256": (3, 3), "socf-512": (4, 3), "socf-1k": (5, 3), "socf-4k": (7, 3), "socf-w4": (7, 2), "socf-w16": (5, 4)}
CORES = {
    "single": dict(src=PIPE, m=False, csr=False, has=["i"]),
    "pipe": dict(src=PIPE, m=False, csr=False, has=["i"]),
    "pipem": dict(src=PIPE, m=True, csr=False, has=["i", "m"]),
    "core": dict(src=PIPE, m=True, csr=True, has=["i", "m", "csr"]),
    **{f"step{k}": dict(src=["steps/rv_pkg_6", *PIPE[1:-1], f"steps/rv_core_{k}"], m=True, csr=True, has=["i", "m", "csr"]) for k in range(1, 7)},
    "corex": dict(src=PIPE, m=True, csr=True, has=["i", "m", "csr", "own"], own=True),
    "corexw": dict(src=PIPE, m=True, csr=True, has=["own"], own=True, waits=3),                # ... and late memories
    "early": dict(src=[*PIPE[:-1], "steps/rv_core_early"], m=True, csr=True, has=["i", "m", "csr"]),
    "corew": dict(src=PIPE, m=True, csr=True, has=["i", "m", "csr"], waits=3),                 # both memories wait 0 to 3 cycles
    "axi0": dict(src=PIPE, m=True, csr=True, has=["i", "m", "csr"], late=2),                   # data through rv_axil, the fastest slave
    "soc": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["soc"]),                          # the system of Chapter 14
    "tasks": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["tasks"]),                      # ... with several tasks (Chapter 19)
    "bugs": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["bugs"]),                        # ... with the programs of Chapter 22
    "boot": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["boot"]),                        # ... with the boot loader (Chapter 16)
    "socall": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["i", "m", "csr"], aw=15),      # the programs of the cores on it
    **{k: dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["flash"], flash=v) for k, v in CACHES.items()},
    "board": dict(src=SOC, tb="tb_soc", m=True, csr=True, has=["board"], flash=(6, 3), own=True, board=True),                    # the complete chip (Chapter 21)
    "axi3": dict(src=PIPE, m=True, csr=True, has=["i", "m", "csr"], waits=3, late=2),          # ... and a slow one
}

UI = """add addi and andi auipc beq bge bgeu blt bltu bne fence_i jal jalr lb lbu ld_st lh lhu lui lw or ori sb sh simple sll slli
slt slti sltiu sltu sra srai srl srli st_ld sub sw xor xori""".split()
MI = """csr illegal instret_overflow lh-misaligned lw-misaligned ma_addr ma_fetch mcsr sbreak scall sh-misaligned shamt sw-misaligned
zicntr""".split()     # not breakpoint and pmpaddr: they need optional units (Sdtrig, PMP)
UM = "div divu mul mulh mulhsu mulhu rem remu".split()

P = dict(march="rv32im_zicsr_zifencei", needs=["csr"], env="RISCV_TESTS/env/p", ld="tests/env/link_p.ld")
def c(*src, march="rv32im_zicsr", needs=("csr",), opt="-O2", cycles=400_000, flags=(), ld="sw/link.ld"):
    """A program in C with the start-up code of the book."""
    return dict(src=["sw/start.S", *[f"sw/{s}" for s in src]], march=march, needs=list(needs), ld=ld, cycles=cycles,
                flags=[opt, "-ffreestanding", "-Wall", "-Wextra", "-Werror", "-msmall-data-limit=0", *flags], libs=["-lgcc"])


def s(*src, **o):
    """A program for the complete system."""
    return c(*src, needs=("soc",), **{"ld": "sw/soc.ld", **o})


PROGRAMS = {
    "a-sum": dict(src=["tests/asm/sum.S"], march="rv32i", needs=["i"], numeric=True),
    "a-squares": dict(src=["tests/asm/squares.S"], march="rv32i", needs=["i"], numeric=True),
    **{f"a-{t}": dict(src=[f"tests/asm/{t}.S"], march="rv32i", needs=["i"], numeric=True) for t in ("apart", "close", "load")},
    **{f"a-{t}": dict(src=[f"tests/asm/{t}.S"], march="rv32im", needs=["m"], numeric=True) for t in ("mul", "div")},
    "a-trap": dict(src=["tests/asm/trap.S"], march="rv32i_zicsr", needs=["csr"], numeric=True),
    "a-irq": dict(src=["tests/asm/irq.S", "sw/tick.S"], march="rv32i_zicsr", needs=["csr"], numeric=True, irqs=1),
    "a-back": dict(src=["tests/asm/back.S", "sw/tick.S"], march="rv32i_zicsr", needs=["csr"], numeric=True),
    **{f"a-{t}": dict(src=[f"tests/asm/{t}.S"], march="rv32i", needs=["soc"]) for t in ("pins", "hello")},
    "c-primes": c("primes.c", march="rv32i", needs=["i"]),
    "c-primes-m": c("primes.c", march="rv32im", needs=["m"]),
    "c-average": c("average.c", march="rv32i", needs=["i"], flags=["-fno-inline", "-fno-ipa-cp"]),
    "c-average-O0": c("average.c", march="rv32i", needs=["i"], opt="-O0"),
    "c-average-m": c("average.c", march="rv32im", needs=["m"], flags=["-fno-inline", "-fno-ipa-cp"]),
    "c-sort": c("sort.c"),
    "c-regs": s("regs.c"),
    "c-volatile": s("volatile.c", "uart.c", "print.c"),
    "c-race": s("race.c", "uart.c", "print.c", cycles=2_000_000),
    "c-monitor": s("monitor.c", "uart.c", "timer.c", "print.c", cycles=2_000_000),
    "a-stub": dict(src=["tests/asm/stub.S"], march="rv32i", needs=["nobody"]),
    "a-conflict": dict(src=["tests/asm/conflict.S"], march="rv32i", needs=["flash"], ld="sw/flash.ld", cycles=1_600_000),
    "c-work": c("work.c", cycles=600_000),
    "c-work-f": c("work.c", needs=("flash",), ld="sw/flash.ld", cycles=1_600_000),
    "c-work-r": c("work.c", needs=("flash",), ld="sw/flash_ro.ld", cycles=1_600_000),                              # constants in the RAM
    "c-work-q": c("work.c", needs=("flash",), ld="sw/flash_ro.ld", cycles=1_600_000, flags=["-DIN_RAM"]),         # ... and two functions
    "c-dot": c("dot.c", needs=("own",)),
    **{n: {**s(src, "kernel.c", "switch.S", "uart.c", "timer.c", "print.c", cycles=2_000_000, flags=f), "needs": ["tasks"]}
       for n, src, f in (("c-tasks", "tasks.c", []), ("c-tasks-turn", "tasks.c", ["-DIN_TURN"]), ("c-mixed", "mixed.c", []), ("c-mixed-lock", "mixed.c", ["-DLOCK"]))},
    "c-rtos": {**s("rtos.c", "uart.c", "timer.c", "print.c", cycles=2_000_000, flags=["-Wno-int-to-pointer-cast", "-DconfigTICK_RATE_HZ=20000", "-Isw/freertos", "-IRTOS/include",
                   "-IRTOS/portable/GCC/RISC-V", "-IRTOS/portable/GCC/RISC-V/chip_specific_extensions/RV32I_CLINT_no_extensions"]), "needs": ["tasks"],
               "more": [f"RTOS/{x}" for x in ("tasks.c", "queue.c", "list.c", "portable/GCC/RISC-V/port.c", "portable/GCC/RISC-V/portASM.S", "portable/MemMang/heap_4.c")],
               "libs": ["-lc", "-lgcc"]},
    "c-boot-f": {**s("boot.c", march="rv32im_zicsr_zifencei", ld="sw/boot.ld", flags=["-DSTART_MS=1", "-DGAP_MS=1"]), "needs": ["nobody"], "app": "a-stub"},   # for the board: then into the flash
    # Chapter 22: programs with one mistake (bug-01) and without it (bug-01-r); the mistakes of 02, 08 and 11 are in the core, see tests/bugs.py
    **{f"bug-{n:02}{r}": {**s(f"bugs/bug{n:02}.c", *(["bugs/bug04.S"] if n == 4 else []), "uart.c", "timer.c", "print.c", cycles=1_000_000, flags=["-Wno-type-limits", "-Wno-unused-function", *["-DRIGHT"][:len(r) // 2]]), "needs": ["bugs"]}
       for n in (0, 1, 3, 4, 5, 6, 9, 10, 11, 12) for r in ("", "-r")},
    **{f"bug-{n:02}": dict(src=[f"sw/bugs/bug{n:02}.S"], march="rv32im", needs=["bugs"], ld="sw/soc.ld") for n in (2, 7, 8)},
    # the same for the real board: half a second for the boot loader, and no end
    "c-boot-board": {**s("boot.c", march="rv32im_zicsr_zifencei", ld="sw/boot.ld"), "needs": ["nobody"], "app": "a-stub"},
    "c-board": {**s("bearing.c", "kernel.c", "switch.S", "uart.c", "timer.c", "print.c", ld="sw/board_fast.ld", flags=["-DFRAMES=0xFFFFFFFFu", "-DTABLES_IN_RAM", "-DOWN", "-ffunction-sections"]), "needs": ["nobody"]},
    **{f"c-bearing-{k}": {**s("bearing.c", "kernel.c", "switch.S", "uart.c", "timer.c", "print.c", ld="sw/board_fast.ld" if k == 4 else "sw/board.ld", cycles=6_000_000, flags=f), "needs": ["board"], "stub": "c-boot-f"}
       for k, f in enumerate((["-DFRAMES=2"], ["-DFRAMES=4", "-DTABLES_IN_RAM"], ["-DFRAMES=4", "-DTABLES_IN_RAM", "-DOWN"], ["-DFRAMES=4", "-DTABLES_IN_RAM", "-DOWN", "-ffunction-sections"]), 1)},
    "c-sort-f": c("sort.c", march="rv32i", needs=("flash",), ld="sw/flash.ld", flags=["-DNO_COUNTERS"], cycles=1_600_000),
    "c-app": s("app.c", ld="sw/app.ld") | {"needs": ["loader"]},                                                   # only through the boot loader
    "c-boot": {**s("boot.c", march="rv32im_zicsr_zifencei", ld="sw/boot.ld", flags=["-DSTART_MS=1", "-DGAP_MS=1"], cycles=2_500_000), "needs": ["boot"], "app": "c-app", "frames": ["flip", "lost", "size", "good"]},
    "c-boot-old": {**s("boot.c", march="rv32im_zicsr_zifencei", ld="sw/boot.ld", flags=["-DSTART_MS=1", "-DGAP_MS=1"]), "needs": ["boot"], "app": "c-app"},             # nobody calls: the program in the memory
    "c-ticks": {**c("ticks.c", "tick.S"), "irqs": 1},
    "c-ticks-0": c("ticks.c", "tick.S"),
    "c-sort-i": c("sort.c", march="rv32i", needs=["i"], flags=["-DNO_COUNTERS"]),
    **{f"ui-{t}": dict(src=[f"RISCV_TESTS/isa/rv32ui/{t}.S"], march="rv32i_zifencei", needs=["i"]) for t in UI},
    **{f"um-{t}": dict(src=[f"RISCV_TESTS/isa/rv32um/{t}.S"], march="rv32im", needs=["m"]) for t in UM},
    "own-jalr-odd": dict(src=["tests/asm/jalr_odd.S"], march="rv32i", needs=["i"]),
    **{f"far-{k}": dict(random=k, far=True, cycles=5000, needs=["i"]) for k in range(8)},
    **{f"mi-{t}": dict(P, src=[f"RISCV_TESTS/isa/rv32mi/{t}.S"]) for t in MI},
    **{f"p-ui-{t}": dict(P, src=[f"RISCV_TESTS/isa/rv32ui/{t}.S"]) for t in UI},
    **{f"p-um-{t}": dict(P, src=[f"RISCV_TESTS/isa/rv32um/{t}.S"]) for t in UM},
    **{f"rand-{k:03}": dict(random=k, cycles=6000, needs=["i"]) for k in range(60)},
    **{f"randm-{k:03}": dict(random=1000 + k, m=True, cycles=20000, needs=["m"]) for k in range(60)},
    **{f"randx-{k:03}": dict(random=5000 + k, m=True, own=True, cycles=20000, needs=["own"]) for k in range(60)},
    **{f"randf-{k:03}": dict(random=4000 + k, m=True, cycles=800_000, needs=["flash"]) for k in range(30)},
    **{f"randt-{k:03}": dict(random=2000 + k, m=True, traps=True, cycles=30000, needs=["csr"]) for k in range(60)},
    **{f"randi-{k:03}": dict(random=3000 + k, m=True, traps=True, irqs=k + 1, cycles=60000, needs=["csr"]) for k in range(60)},
}
PROGRAMS["bug-10"]["src"][0] = "sw/bugs/bug10.S"
