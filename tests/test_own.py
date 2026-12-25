"""test_own.py - the unit for dot products alone: random and extreme numbers, and somebody who takes the result late."""
import os
import random

import cocotb
from cocotb.triggers import FallingEdge
from book import Recorder, clock, fact


def dot(a, b):
    s = lambda w, k: ((w >> k & 255) ^ 128) - 128                               # noqa: E731
    return sum(s(a, k) * s(b, k) for k in (0, 8, 16, 24)) & 0xFFFFFFFF


@cocotb.test()
async def unit(dut):
    r = random.Random(18)
    dut.rst.value, dut.start.value, dut.take.value, dut.a.value, dut.b.value = 1, 0, 1, 0, 0
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    rec = Recorder(os.environ["WAVE"], clk=dut.clk, start=dut.start, a=dut.a, b=dut.b, done=dut.done, take=dut.take, result=dut.result)
    cases = [(0x01020304, 0x05060708), (0x80808080, 0x80808080), (0x7F7F7F7F, 0x80808080), (0xFFFFFFFF, 0x01010101)]
    cases += [tuple(int.from_bytes(bytes(r.choice([0x80, 0x7F, 0, 0xFF, r.randrange(256)]) for _ in range(4)), "little") for _ in "ab") for _ in range(2000)]
    for n, (a, b) in enumerate(cases):
        dut.start.value, dut.a.value, dut.b.value = 1, a, b
        await FallingEdge(dut.clk)
        dut.start.value, dut.a.value, dut.b.value = 0, r.getrandbits(32), r.getrandbits(32)      # the operands are gone
        late = 1 if n == 1 else 0 if n < 4 else r.choice([0, 0, 1, 3])
        dut.take.value = late == 0
        while not dut.done.value:
            await FallingEdge(dut.clk)
        for _ in range(late):
            assert int(dut.result.value) == dot(a, b)
            await FallingEdge(dut.clk)
            assert dut.done.value == 1
        assert int(dut.result.value) == dot(a, b), f"{a:08x} {b:08x}"
        dut.take.value = 1
        await FallingEdge(dut.clk)
        assert dut.done.value == 0
        if n == 2:
            rec.stop()
    fact("18-dot.cases", len(cases))
