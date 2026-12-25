"""test_soc.py - waveforms of the complete system."""
import os

import cocotb
from cocotb.triggers import FallingEdge
from book import Recorder, clock


def inside(dut, path):
    for part in path.split("."):
        dut = getattr(dut, part)
    return dut


@cocotb.test()
async def record(dut):
    dut.rst.value, dut.rxd.value, dut.pins_in.value = 1, 1, 0x35
    for s in ("awready", "wready", "bvalid", "bresp", "arready", "rvalid", "rresp", "rdata"):
        dut[s].value = 0
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    for _ in range(int(os.environ.get("FIRST", "0"))):
        await FallingEdge(dut.clk)
    n = int(os.environ["CYCLES"])
    rec = Recorder(os.environ["WAVE"], **({"clk": dut.clk} if n < 1000 else {}), **{s.split(".")[-1]: inside(dut, s) for s in os.environ["SIGNALS"].split()})
    for _ in range(n):
        await FallingEdge(dut.clk)
    rec.stop()
