"""test_bus.py - the bridge from the data bus of the core to AXI4-Lite."""
import random

import cocotb
from cocotb.triggers import FallingEdge, RisingEdge
from book import Recorder, clock, fact


async def reset(dut):
    for s in ("rst", "valid", "awready", "wready", "bvalid", "arready", "rvalid", "addr", "strb", "wdata", "bresp", "rresp", "m_rdata"):
        dut[s].value = int(s == "rst")
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0


class Slave:
    """A memory behind AXI4-Lite. wait() says how many cycles each channel lets the master wait. The rules are checked in every cycle."""

    def __init__(self, dut, wait):
        self.dut, self.wait, self.mem, self.log = dut, wait, {}, []
        self.aw, self.w, self.ar = [], [], []
        for valid, ready, names, queue in (("awvalid", "awready", ["awaddr"], self.aw), ("wvalid", "wready", ["m_wdata", "wstrb"], self.w), ("arvalid", "arready", ["araddr"], self.ar)):
            cocotb.start_soon(self.take(valid, ready, names, queue))
        cocotb.start_soon(self.answer())

    async def take(self, valid, ready, names, queue):
        d = self.dut
        while True:
            await FallingEdge(d.clk)
            if d[valid].value != 1:
                continue
            first = [int(d[n].value) for n in names]
            for _ in range(self.wait(valid)):
                await FallingEdge(d.clk)
                assert d[valid].value == 1 and [int(d[n].value) for n in names] == first, f"{valid} was taken back"
            d[ready].value = 1
            await RisingEdge(d.clk)
            queue.append(first)
            await FallingEdge(d.clk)
            d[ready].value = 0

    async def answer(self):
        d = self.dut
        while True:
            await FallingEdge(d.clk)
            if self.ar:
                (a,), back, data = self.ar.pop(), "r", 0
                data = self.mem.get(a >> 2, 0)
            elif self.aw and self.w:
                (a,), (data, strb), back = self.aw.pop(), self.w.pop(), "b"
                mask = sum(255 << 8 * k for k in range(4) if strb >> k & 1)
                if a < 0x1000:
                    self.mem[a >> 2] = self.mem.get(a >> 2, 0) & ~mask | data & mask
            else:
                continue
            for _ in range(self.wait(back + "valid")):
                await FallingEdge(d.clk)
            d[back + "resp"].value = 0 if a < 0x1000 else 2                # SLVERR: nobody lives there
            d.m_rdata.value = data if back == "r" else 0
            d[back + "valid"].value = 1
            await RisingEdge(d.clk)
            while d[back + "ready"].value != 1:
                await RisingEdge(d.clk)
            await FallingEdge(d.clk)
            d[back + "valid"].value = 0
            d.m_rdata.value = 0


async def access(dut, a, strb=0, w=0):
    """What the core does: a request at one edge, then wait for ready. Returns the word, the error and the cycles."""
    dut.valid.value, dut.addr.value, dut.strb.value, dut.wdata.value = 1, a, strb, w
    await RisingEdge(dut.clk)
    await FallingEdge(dut.clk)
    dut.valid.value, dut.addr.value, dut.wdata.value, dut.strb.value = 0, 0, 0, 0
    n = 1
    while dut.ready.value != 1:
        await FallingEdge(dut.clk)
        n += 1
    return int(dut.rdata.value), int(dut.error.value), n


@cocotb.test()
async def random_accesses(dut):
    """3000 reads and writes with random delays on all five channels, against a dictionary."""
    r = random.Random(1)
    await reset(dut)
    slave, model, errors, longest = Slave(dut, lambda _: r.choice([0, 0, 1, 2, 5])), {}, 0, 0
    for _ in range(3000):
        a, strb = r.choice([4 * r.randrange(16), 4 * r.randrange(16), 0x1000]), r.choice([0, 0, 15, 1, 2, 4, 8, 3, 12])
        w = r.getrandbits(32)
        got, error, n = await access(dut, a, strb, w)
        longest = max(longest, n)
        assert error == (a >= 0x1000)
        errors += error
        if strb and a < 0x1000:
            mask = sum(255 << 8 * k for k in range(4) if strb >> k & 1)
            model[a >> 2] = model.get(a >> 2, 0) & ~mask | w & mask
        elif not strb:
            assert got == model.get(a >> 2, 0), f"{a:x}: {got:08x}, not {model.get(a >> 2, 0):08x}"
        for _ in range(r.choice([0, 0, 1, 3])):
            await FallingEdge(dut.clk)
    assert slave.mem == model and errors > 100
    fact("13-axi.errors", errors)
    fact("13-axi.longest", longest)


@cocotb.test()
async def figure(dut):
    """One store, whose data are taken later than its address, and one load."""
    await reset(dut)
    slow = {"wvalid": 2, "rvalid": 1}
    Slave(dut, lambda channel: slow.get(channel, 0))
    rec = Recorder("13-axi", **{s: dut[s] for s in "clk valid addr strb wdata ready rdata awvalid awready wvalid wready bvalid arvalid arready rvalid m_rdata".split()})
    await FallingEdge(dut.clk)
    await access(dut, 0x48, 15, 0x55)
    await access(dut, 0x48)
    await FallingEdge(dut.clk)
    await FallingEdge(dut.clk)
    rec.stop()
