"""checksum.py - which damages does a checksum find? Random frames, damaged in five ways: python3 tests/checksum.py [frames]"""
import json
import os
import random
import sys
import zlib

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
SUMS = {"sum8": lambda b: sum(b) & 255, "xor8": lambda b: __import__("functools").reduce(int.__xor__, b, 0), "sum32": lambda b: sum(b) & 0xFFFFFFFF, "crc32": zlib.crc32}


def bit(b, r):
    b[r.randrange(len(b))] ^= 1 << r.randrange(8)


def two(b, r):                                     # two different bits
    x, y = r.sample(range(8 * len(b)), 2)
    b[x >> 3] ^= 1 << (x & 7)
    b[y >> 3] ^= 1 << (y & 7)


def swap(b, r):                                    # two neighbors that are not equal
    while True:
        k = r.randrange(len(b) - 1)
        if b[k] != b[k + 1]:
            b[k], b[k + 1] = b[k + 1], b[k]
            return


def burst(b, r):                                   # a disturbance over up to 32 bits: random, but the first and the last bit are wrong
    n = r.randrange(2, 33)
    at, e = r.randrange(8 * len(b) - n), r.getrandbits(n) | 1 | 1 << (n - 1)
    v = int.from_bytes(b, "little") ^ e << at
    b[:] = v.to_bytes(len(b), "little")


def lost(b, r):                                    # a byte is missing, and the next one of the line comes in at the end
    del b[r.randrange(len(b))]
    b.append(r.randrange(256))


frames, r = int(sys.argv[1]) if len(sys.argv) > 1 else 200_000, random.Random(16)
out = {}
for kind in (bit, two, swap, burst, lost):
    missed = dict.fromkeys(SUMS, 0)
    for _ in range(frames):
        good = r.randbytes(256)
        bad = bytearray(good)
        kind(bad, r)
        if bad == good:                            # a lost byte inside of equal ones
            continue
        for name, f in SUMS.items():
            missed[name] += f(good) == f(bad)
    out[kind.__name__] = missed
    print(kind.__name__, missed, flush=True)
os.makedirs(f"{BOOK}/results/facts", exist_ok=True)
json.dump({"frames": frames, **out}, open(f"{BOOK}/results/checksum.json", "w"), indent=1)
