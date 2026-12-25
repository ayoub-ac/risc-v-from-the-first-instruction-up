"""catalog.py - the unit tests with cocotb. The programs that run on the cores are in programs.py."""


def b(dut, gen=None, env=None, test="test_units", src=None):
    return dict(src=[f"{x}.vhd" for x in (src or [])] + [f"{dut}.vhd"], top=dut, test=test, gen=gen or {}, env={"DUT": dut, **(env or {})})


CORE = ["rv_pkg", "rv_muldiv", "rv_csr", "rv_alu"]
SOC = [*CORE, "rv_core", "rv_axil", "mem_sync", "sync_bit", "fifo", "uart_tx", "uart_rx", "rv_gpio", "rv_timer", "rv_uart", "rv_sys"]
NAIVE = ["no forwarding from memory stage", "no forwarding from write back", "register read before it is written", "no wait after a load"]


def stages(prog, name, cycles, mistakes=(), gen=None, **env):
    """Which instruction is in which stage of rv_core, for some cycles after the reset."""
    return {**b("rv_core", gen, {"PROG": prog, "WAVE": name, "CYCLES": str(cycles), **env}, "test_core", CORE), "mistakes": list(mistakes)}


def count(prog, name):
    """Where the cycles of a complete program go."""
    return {**b("rv_core", None, {"PROG": prog, "COUNT": name}, "test_core", CORE), "timeout": 300}


def system(prog, name, cycles, signals, **env):
    """A waveform of the complete system with a program in its memory."""
    return {**b("rv_soc", {"HEX": f"/tmp/rv/prog/{prog}.hex"}, {"PROG": prog, "WAVE": name, "CYCLES": str(cycles), "SIGNALS": signals, **env}, "test_soc", SOC),
            "plus": ["--max-stack-alloc=0"]}


RUNS = {
    "01-trace": b("rv_single", env={"PROG": "a-sum", "WAVE": "01-trace"}, test="test_core", src=["rv_pkg"]),
    "04-loop": b("rv_single", env={"PROG": "c-average", "WAVE": "04-loop", "AT": "138", "ROUND": "2", "CYCLES": "6"}, test="test_core", src=["rv_pkg"]),
    "07-apart": stages("a-apart", "07-apart", 18, NAIVE, SIGNALS="pc_f pc_d pc_e pc_m rd_w data_w we_w"),
    "07-close": stages("a-close", "07-close", 12, NAIVE, SIGNALS="pc_f pc_d pc_e pc_m rd_w data_w we_w"),
    "08-close": stages("a-close", "08-close", 12, KEEP="f1_e f2_e x_e z_e res_m data_w"),
    "08-load": stages("a-load", "08-load", 14, KEEP="f1_e f2_e x_e z_e res_m data_w"),
    "07-bus": stages("a-load", "07-bus", 14, SIGNALS="i_addr i_rdata d_valid d_addr d_rdata"),
    "09-late": stages("a-sum", "09-late", 66, gen={"PREDICT": "false"}),
    "09-guess": stages("a-sum", "09-guess", 52),
    "10-mul": stages("a-mul", "10-mul", 16),
    "10-div": stages("a-div", "10-div", 80, FIRST="28", SIGNALS="g_md.u_md.n g_md.u_md.r g_md.u_md.q g_md.u_md.state hold_e md_result"),
    "09-sort-i": count("c-sort-i", "09-sort-i"),
    "09-primes": count("c-primes", "09-primes"),
    "10-primes-m": count("c-primes-m", "10-primes-m"),
    "12-trap": stages("a-trap", "12-trap", 26, KEEP="trap trap_m"),
    "13-data": stages("a-load", "13-data", 16, D_WAITS="0:2", KEEP="go"),
    "13-fetch": stages("a-load", "13-fetch", 16, I_WAITS="3:2", KEEP="go"),
    "13-back": stages("a-back", "13-back", 40, IRQ_AT="14", D_WAITS="0:4", FIRST="9", SIGNALS="go d_valid d_addr d_ready irq take_irq pc_e"),
    "13-axi": b("rv_axil", test="test_bus", src=["rv_pkg"]),
    "18-dot": b("rv_dot", env={"WAVE": "18-dot"}, test="test_own", src=["rv_pkg"]),
    "14-gpio": b("rv_gpio", test="test_periph", src=["rv_pkg", "sync_bit"]),
    "14-timer": b("rv_timer", test="test_periph", src=["rv_pkg"]),
    "14-uart": b("rv_uart", {"CLK_HZ": 8_000_000, "BAUD": 1_000_000}, test="test_periph", src=["rv_pkg", "sync_bit", "fifo", "uart_tx", "uart_rx"]),
    "14-bus": system("a-pins", "14-bus", 14, "d_valid d_addr d_strb d_rdata late addr_r data_r write pins_out"),
    "14-hello": system("a-hello", "14-hello", 34200, "u_uart.waiting txd"),
    "14-sys": b("rv_sys", test="test_periph", src=["rv_pkg"]),
    "12-irq": stages("a-irq", "12-irq", 60, IRQ_AT="24", KEEP="irq trap trap_m x_e", SIGNALS="irq jump_m trap_m g_csr.u_csr.mie_bit g_csr.u_csr.mpie g_csr.u_csr.epc_r pc_f pc_e valid_e"),
}
