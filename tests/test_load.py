"""test_load.py - tools/load.py talks to the real boot loader. The loader runs in the model of the processor, and a pseudo
terminal takes the place of the cable: python3 tests/test_load.py   (needs pyserial; first tools/run.py -b c-boot)"""
import io
import json
import os
import pty
import sys
import threading
import time
import tty
from contextlib import redirect_stdout

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path[:0] = [os.path.join(BOOK, "tests"), os.path.join(BOOK, "tools")]
import serial  # noqa: E402
from iss import Iss  # noqa: E402
from load import load  # noqa: E402

PROG = os.path.join(os.environ.get("RV_WORK", "/tmp/rv"), "prog")


class Board(Iss):
    """The model with a UART at the end of a pseudo terminal. spoil: these received bytes are changed on the way."""

    def __init__(self, image, spoil=()):
        super().__init__(image, size=1 << 16, soc=True)
        self.master, slave = pty.openpty()
        tty.setraw(slave)
        os.set_blocking(self.master, False)
        self.name, self.slave, self.rx, self.received, self.spoil = os.ttyname(slave), slave, bytearray(), 0, set(spoil)

    def read(self, a, n):
        if a >> 28 not in (2, 0xF):
            return super().read(a, n)
        if a == 0x20000004:                       # UART_RECEIVE
            if not self.rx and self.count % 50 < 8:
                try:
                    for b in os.read(self.master, 256):
                        self.rx.append(b ^ (0x04 if self.received in self.spoil else 0))
                        self.received += 1
                except BlockingIOError:
                    pass
            return self.rx[0] if self.rx else 1 << 31
        return {0x20000008: 3, 0xF0000004: 20_000_000}.get(a, 0)      # "20 MHz": the limits of 1 ms become some 100 ms of Python

    def write(self, a, v, n):
        if a == 0x20000000:
            os.write(self.master, bytes([v & 255]))
        elif a == 0x20000004:
            del self.rx[:1]
        else:
            super().write(a, v, n)

    def run(self):
        while self.exit is None and not getattr(self, "stop", False):
            self.step(self.count & 0xFFFFFFFF)     # the counter mcycle: one instruction, one cycle


def session(spoil):
    board = Board(open(f"{PROG}/c-boot.bin", "rb").read(), spoil)
    thread = threading.Thread(target=board.run, daemon=True)
    thread.start()
    said = io.StringIO()
    with serial.Serial(board.name, 1_000_000, timeout=1) as line:
        with redirect_stdout(said):
            answer = load(line, open(f"{PROG}/c-boot-app.bin", "rb").read())
        text = b""
        until = time.time() + 5
        while answer == b"K" and not text.endswith(b"go\n") and time.time() < until:
            text += line.read(1)
    board.stop = True
    thread.join(5)
    return said.getvalue().split("\n")[:-1], text.decode()


size = os.path.getsize(f"{PROG}/c-boot-app.bin")
good = session([])
again = session([100, size + 9 + 200])             # a wrong bit in the first and in the second attempt
never = session([100, size + 9 + 200, 2 * (size + 9) + 150])
print(good, again, never, sep="\n")
assert good == (["loaded"], "\nloaded: 3 2 1 go\n")
assert again == (["wrong checksum", "wrong checksum", "loaded"], "\nloaded: 3 2 1 go\n")
assert never == (["wrong checksum"] * 3, "")
print("3 sessions, 3 as expected")
