"""test_periph.py - GPIO, timer, UART and the system registers alone, as the bus of the system uses them."""
import os
import random

import cocotb
from cocotb.triggers import FallingEdge, Timer
from book import clock, fact

DUT = os.environ["DUT"]


async def start(dut, **inputs):
    dut.rst.value, dut.write.value, dut.addr.value = 1, 0, 0
    for k, v in inputs.items():
        dut[k].value = v
    await clock(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0


async def write(dut, a, w):
    dut.write.value, dut.addr.value, dut.wdata.value = 1, a, w
    await FallingEdge(dut.clk)
    dut.write.value = 0


async def read(dut, a):
    dut.addr.value = a
    await Timer(1, "ns")
    return int(dut.rdata.value)


@cocotb.test(skip=DUT != "rv_gpio")
async def gpio(dut):
    r, q = random.Random(1), 0
    await start(dut, pins_in=0x35)
    for _ in range(500):
        a, w = r.choice([0, 4, 8, 12]), r.getrandbits(8)
        await write(dut, a, w)
        q = {0: w, 4: q, 8: q | w, 12: q & ~w}[a]
        assert int(dut.pins_out.value) == q == await read(dut, 0)
    assert await read(dut, 4) == 0x35
    dut.pins_in.value = 0x36
    await FallingEdge(dut.clk)
    assert await read(dut, 4) == 0x35                    # two flip-flops
    await FallingEdge(dut.clk)
    assert await read(dut, 4) == 0x36


@cocotb.test(skip=DUT != "rv_timer")
async def timer(dut):
    await start(dut, wdata=0)
    a = await read(dut, 0)
    for _ in range(10):
        await FallingEdge(dut.clk)
    assert await read(dut, 0) == a + 10
    assert int(dut.irq.value) == 0                       # after a reset mtimecmp is as large as possible
    # a carry from the lower half into the upper one
    await write(dut, 0, 0xFFFFFFFE)
    await FallingEdge(dut.clk)
    await FallingEdge(dut.clk)
    assert (await read(dut, 4), await read(dut, 0)) == (1, 0)
    # the time 1:20 comes, then the limit moves to 1:60
    await write(dut, 12, 0xFFFFFFFF)
    await write(dut, 8, 20)
    await write(dut, 12, 1)
    while int(dut.irq.value) == 0:
        await FallingEdge(dut.clk)
    now = await read(dut, 0)
    fact("14-timer.late", now - 20)
    assert now == 21
    for _ in range(5):
        await FallingEdge(dut.clk)
        assert int(dut.irq.value) == 1                   # it stays until somebody answers
    await write(dut, 8, 60)
    await FallingEdge(dut.clk)
    assert int(dut.irq.value) == 0
    await write(dut, 12, 2)                              # now the upper half decides: 1:80 is before 2:60
    await write(dut, 0, 80)
    await FallingEdge(dut.clk)
    await FallingEdge(dut.clk)
    assert int(dut.irq.value) == 0


BIT = 8                                                  # clock cycles; generics CLK_HZ and BAUD


async def send(dut, byte, stop=1):
    for b in (0, *((byte >> k) & 1 for k in range(8)), stop, 1):
        dut.rxd.value = b
        for _ in range(BIT):
            await FallingEdge(dut.clk)


async def listen(dut, out):
    while True:
        await FallingEdge(dut.txd)
        await Timer(BIT * 10 + BIT * 5, "ns")
        v = 0
        for k in range(8):
            v |= int(dut.txd.value) << k
            await Timer(BIT * 10, "ns")
        assert int(dut.txd.value) == 1
        out.append(v)


@cocotb.test(skip=DUT != "rv_uart")
async def uart(dut):
    r, out = random.Random(2), []
    await start(dut, wdata=0, rxd=1)
    cocotb.start_soon(listen(dut, out))
    # sending: a program that looks whether there is room
    want = [r.getrandbits(8) for _ in range(60)]
    assert await read(dut, 8) == 3
    for n, b in enumerate(want):
        while not await read(dut, 8) & 1:
            await FallingEdge(dut.clk)
        await write(dut, 0, b)
        assert not await read(dut, 8) & 2, f"byte {n}: 'all sent' directly after a write"
    while not await read(dut, 8) & 2:
        await FallingEdge(dut.clk)
        assert await read(dut, 8) & 2 or len(out) < 60 or int(dut.txd.value) == 1
    assert out == want
    # a program that does not look loses bytes: room for 16, and one is on its way
    out.clear()
    for b in range(40):
        await write(dut, 0, b)
    while not await read(dut, 8) & 2:
        await FallingEdge(dut.clk)
    fact("14-uart.kept", len(out))
    assert out == list(range(len(out)))
    # receiving
    assert await read(dut, 4) >> 31 == 1
    await write(dut, 12, 1)                              # an interrupt while a byte is there
    for b in (0x55, 0xA3, 0x00):
        await send(dut, b)
    assert int(dut.irq.value) == 1
    for b in (0x55, 0xA3, 0x00):
        assert await read(dut, 4) == b == await read(dut, 4)     # reading changes nothing
        await write(dut, 4, 0)
        for _ in range(2):
            await FallingEdge(dut.clk)
    assert await read(dut, 4) >> 31 == 1 and int(dut.irq.value) == 0
    # too many bytes, and a wrong stop bit
    for b in range(18):
        await send(dut, b)
    assert await read(dut, 8) & 0x1C == 0x0C             # a byte is there, a byte was lost
    await send(dut, 0xFF, stop=0)
    assert await read(dut, 8) & 0x18 == 0x18
    await write(dut, 8, 0)
    assert await read(dut, 8) & 0x18 == 0
    assert await read(dut, 4) == 0


@cocotb.test(skip=DUT != "rv_sys")
async def sys(dut):
    await start(dut, failed=0, where_at=0)
    assert await read(dut, 0) == 0x52563031 and await read(dut, 4) == 100_000_000 and await read(dut, 8) == 0
    for a in (0x60000004, 0x70000000):
        dut.failed.value, dut.where_at.value = 1, a
        await FallingEdge(dut.clk)
        dut.failed.value = 0
    assert await read(dut, 8) == 0x60000004              # the first one stays
    dut.write.value, dut.addr.value = 1, 8
    await FallingEdge(dut.clk)
    dut.write.value = 0
    assert await read(dut, 8) == 0
