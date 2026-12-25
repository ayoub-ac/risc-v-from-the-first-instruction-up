"""cache.py - how many misses has a cache? The model executes a program, and caches of many sizes look at its addresses:

    python3 tools/run.py -b -c core c-work c-sort-f ; python3 tests/cache.py        (results/cache.json)
"""
import json
import os
import sys
from collections import OrderedDict

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tests"))
from iss import Iss  # noqa: E402

PROG = os.path.join(os.environ.get("RV_WORK", "/tmp/rv"), "prog")


class Mem(bytearray):                             # the flash begins at 80300000
    def __getitem__(self, s):
        if isinstance(s, slice) and s.start >> 31:
            return self.flash[s.start - 0x80300000:s.stop - 0x80300000]
        return super().__getitem__(s)


class FlashIss(Iss):
    def read(self, a, n):
        if a >> 28 == 8 and a % n == 0:
            return int.from_bytes(self.mem.flash[a - 0x80300000:a - 0x80300000 + n], "little")
        return super().read(a, n)


def addresses(name):
    flash = open(f"{PROG}/{name}.bin", "rb").read()
    iss = FlashIss(b"", size=1 << 16, soc=True)
    iss.mem = Mem(iss.mem)
    iss.mem.flash, iss.pc = flash + b"\xff" * 64, 0x80300000
    pcs = []
    while iss.exit is None:
        pcs.append(iss.pc)
        iss.step()
    assert iss.exit == 1, name
    return pcs


def misses(pcs, lines, words, ways=1):
    """A cache with this many lines; ways > 1: a line may lie at several places, and the oldest one goes."""
    size, sets = 4 * words, lines // ways
    where, n = [OrderedDict() for _ in range(sets)], 0
    for pc in pcs:
        line = pc // size
        s = where[line % sets]
        if line in s:
            s.move_to_end(line)
        else:
            n += 1
            if len(s) == ways:
                s.popitem(last=False)
            s[line] = 1
    return n


out = {}
for name in ("c-work-f", "c-sort-f"):
    pcs = addresses(name)
    r = {"insns": len(pcs), "code": len({p for p in pcs}) * 4}
    for words in (4, 8, 16):
        r[f"w{words}"] = {4 * words * lines: misses(pcs, lines, words) for lines in (2, 4, 8, 16, 32, 64, 128, 256) if 128 <= 4 * words * lines <= 4096}
    r["two ways"] = {32 * lines: misses(pcs, lines, 8, 2) for lines in (4, 8, 16, 32, 64, 128)}
    out[name] = r
    print(name, json.dumps(r))
json.dump(out, open(f"{BOOK}/results/cache.json", "w"), indent=1)
