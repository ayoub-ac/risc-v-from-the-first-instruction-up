"""builds.py - the Vivado builds behind the numbers of the book. Part and tool: XC7A35T-1CSG324C, Vivado 2025.2."""
PART = "xc7a35tcsg324-1"


def v(top, period=0, src=None, xdc=None, **gen):
    return dict(top=top, src=[f"{s}.vhd" for s in src or []] + [f"{top}.vhd"], period=period, gen=gen, xdc=xdc)


CORE = ["rv_pkg", "rv_muldiv", "rv_csr", "rv_alu", "mem_sync", "rv_core"]
SOC = [*CORE, "rv_axil", "sync_bit", "fifo", "uart_tx", "uart_rx", "rv_gpio", "rv_timer", "rv_uart", "rv_sys", "axi_regs", "rv_soc"]
BUILDS = {
    "single": v("single_top", 12.0, ["rv_pkg", "mem_async", "rv_single"]),
    "pipe-i": v("core_top", 6.0, CORE, M_EXT="false", ZICSR="false", PREDICT="false"),
    "pipe-ip": v("core_top", 6.0, CORE, M_EXT="false", ZICSR="false", PREDICT="true"),
    "pipe-im": v("core_top", 6.0, CORE, M_EXT="true", ZICSR="false", PREDICT="false"),
    "core": v("core_top", 6.0, CORE),
    **{f"step{k}": v("core_top", 6.0, ["steps/rv_pkg_6", *CORE[1:-1], f"steps/rv_core_{k}"]) for k in range(1, 7)},
    "soc": v("soc_top", 7.0, SOC),
    **{f"soc{kb}": v("soc_top", 7.0, SOC, AW=str(aw)) for kb, aw in ((16, 12), (32, 13))},       # less memory
    "socf": v("socf_top", 7.0, [*SOC, "rv_dot", "rv_corex", "flash_read", "rv_flash", "rv_socf"]),                    # with flash and cache (Chapter 17)
    "axil": v("rv_axil", 6.0, ["rv_pkg"]),
    "corex": v("corex_top", 6.0, [*CORE[:-1], "rv_dot", "rv_corex"]),                            # with an instruction of its own (Chapter 18)
    "early": v("core_top", 6.0, [*CORE[:-1], "steps/rv_core_early"]),
}
# The same circuits with two other periods: how much of a difference is luck (Chapter 11).
BUILDS.update({f"{name}@{p}": {**BUILDS[name], "period": p} for name in (*[f"step{k}" for k in range(1, 7)], "core", "early", "corex") for p in (5.5, 6.5)})
BUILDS.update({f"{name}@{p}": {**BUILDS[name], "period": p} for name in ("soc", "soc16", "soc32", "socf") for p in (6.5, 7.5)})
