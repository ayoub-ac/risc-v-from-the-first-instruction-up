"""test_core.py - waveforms and stage diagrams of the cores for the figures: PROG is the program, WAVE the name of the recording."""
import json
import os

import cocotb
from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge, Timer
from book import OUT, Recorder, clock, fact

PROG = os.environ["PROG"]


def words():
    path = os.path.join(os.environ.get("RV_WORK", "/tmp/rv"), "prog", PROG + ".hex")
    m = [int(x, 16) for x in open(path)]
    return m + [0] * (32768 - len(m))


@cocotb.test(skip=os.environ["DUT"] != "rv_single")
async def single(dut):
    mem = words()

    async def memory():
        while True:
            await Timer(1, "ns")
            a, d = dut.imem_addr.value, dut.dmem_addr.value
            dut.imem_data.value = mem[a.to_unsigned() >> 2 & 32767] if a.is_resolvable else 0
            dut.dmem_rdata.value = mem[d.to_unsigned() >> 2 & 32767] if d.is_resolvable else 0

    dut.rst.value = 1
    cocotb.start_soon(memory())
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    at, n = int(os.environ.get("AT", "0"), 16), int(os.environ.get("ROUND", "1"))
    while n:                                 # until this address is executed for the n-th time
        n -= dut.pc.value.to_unsigned() == at
        if n:
            await FallingEdge(dut.clk)
    more = {"x1": dut.regs[1], "x2": dut.regs[2]} if PROG == "a-sum" else {"y": dut.y, "dmem_rdata": dut.dmem_rdata, "rd_data": dut.rd_data}
    rec = Recorder(os.environ["WAVE"], clk=dut.clk, pc=dut.pc, insn=dut.insn, taken=dut.taken, **more)
    for _ in range(int(os.environ.get("CYCLES", "12"))):
        await FallingEdge(dut.clk)
    rec.stop()


class Memories:
    """Program and data behind a clock edge, as mem_sync.vhd: an address in one cycle, the word in the next.
    I_WAITS and D_WAITS: number of an access and its additional cycles, "3:2 5:1"."""

    def __init__(self, dut):
        self.dut, self.mem, self.exit, self.answered = dut, words(), None, False
        self.waits = [dict(map(int, x.split(":")) for x in os.environ.get(k, "").split()) for k in ("I_WAITS", "D_WAITS")]
        self.n, self.left, self.word = [0, 0], [0, 0], [None, None]

    def look(self):
        """The requests of this cycle, seen at the falling edge."""
        d, m = self.dut, self.mem
        self.i = m[d.i_addr.value.to_unsigned() >> 2 & 32767] if d.i_en.value == 1 else None
        self.d = None
        if d.d_valid.value == 1 and d.d_ready.value == 1:
            a, strb, w = d.d_addr.value.to_unsigned(), d.d_strb.value.to_unsigned(), d.d_wdata.value.to_unsigned()
            self.d = m[a >> 2 & 32767] if a >> 28 != 4 else 0
            mask = sum(255 << 8 * k for k in range(4) if strb >> k & 1)
            if a >> 28 == 4:
                self.exit = w if strb and a & 15 == 0 else self.exit
                self.answered |= bool(strb) and a & 15 == 8
            else:
                m[a >> 2 & 32767] = m[a >> 2 & 32767] & ~mask | w & mask

    def answer(self):
        """After the rising edge."""
        for k, new, data, ready in ((0, self.i, self.dut.i_rdata, self.dut.i_ready), (1, self.d, self.dut.d_rdata, self.dut.d_ready)):
            if new is not None:
                self.word[k], self.left[k], self.n[k] = new, self.waits[k].get(self.n[k], 0) + 1, self.n[k] + 1
            if self.left[k]:
                self.left[k] -= 1
                ready.value = not self.left[k]
                if not self.left[k]:
                    data.value = self.word[k]


class Stages:
    """Follows every instruction from fetch to write back. The rules are written again here, and
    each cycle the addresses in the core must agree with them."""

    def __init__(self, dut):
        self.dut, self.rows, self.n, self.now, self.bubbles = dut, [], 0, dict(F=None, D=None, E=None, M=None, W=None), {}
        self.now["F"] = self.new()

    def new(self):
        self.rows.append({"pc": self.dut.pc_f.value.to_unsigned(), "cells": {}})
        return self.rows[-1]

    def bit(self, name):
        return self.dut[name].value == 1

    def look(self):
        d, now = self.dut, self.now
        for stage, pc, valid in (("F", "pc_f", None), ("D", "pc_d", "valid_d"), ("E", "pc_e", "valid_e"), ("M", "pc_m", "valid_m")):
            row = now[stage]
            assert valid is None or self.bit(valid) == isinstance(row, dict), f"cycle {self.n}: {stage} holds {row}"
            assert not isinstance(row, dict) or row["pc"] == d[pc].value.to_unsigned(), f"cycle {self.n}: {stage} is another instruction"
        for stage, row in now.items():
            if isinstance(row, dict):
                row["cells"][self.n] = stage
        jump, hold_e, hazard, guess, trap, go = (self.bit(x) for x in ("jump_m", "hold_e", "hazard", "guess", "trap", "go"))
        hold_d, ready, e, dec = self.bit("hold_d"), d.i_ready.value == 1, now["E"], now["D"]
        if not go:                                                   # the memory stage waits, and everybody with it
            self.why, self.n = "memory", self.n + 1
            return
        done = isinstance(e, dict) and not jump and not hold_e and not trap
        if trap:
            e["killed"] = self.n
        for killed in [x for x in (now["F"], dec, e) if jump and isinstance(x, dict)]:
            killed["killed"] = self.n
        # what execute does in this cycle: an instruction, a wait or a bubble with a reason
        self.why = "done" if done else "wrong way" if jump else "trap" if trap else "wait" if hold_e else e
        now["W"], now["M"] = now["M"], e if done else None
        if not hold_e:
            now["E"] = dec if isinstance(dec, dict) and ready and not hazard and not jump else "wrong way" if jump else "fetch" if not ready else "load" if hazard else dec
        if jump:
            now["D"], now["F"] = "wrong way", None
        elif ready and not hold_d:
            if guess:
                now["F"]["killed"] = self.n
            now["D"], now["F"] = "guess" if guess else now["F"], None
        self.n += 1

    def after(self):
        """After the rising edge pc_f may have a new address."""
        if self.now["F"] is None:
            self.now["F"] = self.new()


def inside(dut, path):
    """A signal of the core or of a block in it: g_md.u_md.q."""
    for part in path.split("."):
        dut = getattr(dut, part)
    return dut


async def start(dut):
    m = Memories(dut)
    dut.rst.value, dut.irq.value, dut.i_ready.value, dut.d_ready.value = 1, 0, 1, 1
    dut.i_rdata.value = dut.d_rdata.value = 0
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    await Timer(1, "ns")
    return m


@cocotb.test(skip=os.environ["DUT"] != "rv_core" or "COUNT" in os.environ)
async def stages(dut):
    """Which instruction is in which stage: results/stages/<WAVE>.json, and a waveform of the same cycles if SIGNALS names some."""
    m, name, last = await start(dut), os.environ["WAVE"], int(os.environ["CYCLES"])
    s, rec, first = Stages(dut), None, int(os.environ.get("FIRST", "0"))
    keep, seen = os.environ.get("KEEP", "").split(), []
    for n in range(last):
        if n == first and "SIGNALS" in os.environ:
            rec = Recorder(name, clk=dut.clk, **{x.split(".")[-1]: inside(dut, x) for x in os.environ["SIGNALS"].split()})
        if n == int(os.environ.get("IRQ_AT", "-1")):
            dut.irq.value = 2
            await Timer(1, "ps")
        seen.append({x: str(dut[x].value) for x in ("jump_m", "hold_e", "hazard", "guess", "redirect", *keep)})
        m.look()
        s.look()
        await RisingEdge(dut.clk)
        m.answer()
        if m.answered:
            dut.irq.value, m.answered = 0, False
        await FallingEdge(dut.clk)
        s.after()
    if rec:
        rec.stop()
    path = os.path.join(OUT, "stages", f"{name}.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"prog": PROG, "rows": s.rows, "cycles": seen, "regs": [str(dut.regs[k].value) for k in range(32)]}, f, separators=(",", ":"))


@cocotb.test(skip=os.environ["DUT"] != "rv_core" or "COUNT" not in os.environ)
async def count(dut):
    """Where the cycles of a complete program go: results/facts/<COUNT>.*.json."""
    m, s, total = await start(dut), Stages(dut), {}
    while m.exit is None:
        m.look()
        s.look()
        s.rows.clear()
        total[s.why] = total.get(s.why, 0) + 1
        await RisingEdge(dut.clk)
        m.answer()
        await FallingEdge(dut.clk)
        s.after()
    assert m.exit == 1
    dut._log.info(f"{PROG}: {total}, {sum(total.values())} cycles")
    for key in ("done", "load", "guess", "wrong way", "wait", None):
        fact(f"{os.environ['COUNT']}.{(key or 'start').replace(' way', '')}", total.get(key, 0))
    fact(f"{os.environ['COUNT']}.cycles", sum(total.values()))
