"""book.py - what the tests hand over to the book: numbers (fact) and waveforms (record)."""
import json
import os

import cocotb
from cocotb.simtime import get_sim_time
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge

OUT = os.environ["BOOK_OUT"]


def fact(key, value):
    """A number for the text: {{fact:key}}."""
    path = os.path.join(OUT, "facts", f"{key}.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(value, f)


async def clock(signal, period_ns=10):
    """Starts a clock and returns at a falling edge: inputs change half a period before they are used."""
    cocotb.start_soon(Clock(signal, period_ns, "ns").start())
    await FallingEdge(signal)


def _text(handle):
    return str(handle.value)


class Recorder:
    """Writes every change of some signals until stop(): results/waves/<name>.json."""

    def __init__(self, name, **signals):
        self.name, self.signals = name, signals
        self.t0 = get_sim_time("ps")
        self.trace = {k: [[0, _text(s)]] for k, s in signals.items()}
        self.tasks = [cocotb.start_soon(self._watch(k, s)) for k, s in signals.items()]

    async def _watch(self, key, handle):
        while True:
            await handle.value_change
            self.trace[key].append([get_sim_time("ps") - self.t0, _text(handle)])

    def stop(self):
        for t in self.tasks:
            t.cancel()
        path = os.path.join(OUT, "waves", f"{self.name}.json")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"end": get_sim_time("ps") - self.t0, "signals": self.trace}, f, separators=(",", ":"))
