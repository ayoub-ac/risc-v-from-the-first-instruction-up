"""pairs.py - which pairs of dependent instructions do the random programs contain? python3 tests/pairs.py

A pair: who gives a value (arithmetic, load, jump), who takes it (operand a, operand b, data of a store, comparison of a branch),
at a distance of 1, 2 or 3. Results: results/facts/08-pairs.*.json.
"""
import json
import os

from iss import Iss
from randprog import program

FACTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "results", "facts")
ALL = {(give, take, d) for give in ("arith", "load", "jump") for take in ("a", "b", "store", "branch") for d in (1, 2, 3)}


def pairs(seed):
    iss, last, seen = Iss(b"".join(w.to_bytes(4, "little") for w in program(seed, True)), zicsr=False), [], set()
    while iss.exit is None and iss.count < 20000:
        _, insn, rd, *_ = iss.step()
        op, a, b = insn & 127, insn >> 15 & 31, insn >> 20 & 31
        takes = {0x33: [("a", a), ("b", b)], 0x23: [("a", a), ("store", b)], 0x63: [("branch", a), ("branch", b)]}.get(op, [("a", a)] if op in (0x13, 0x03, 0x67) else [])
        for take, r in takes:
            d = next((k for k, (_, x) in enumerate(last, 1) if x == r), None) if r else None      # the youngest one
            if d:
                seen.add((last[d - 1][0], take, d))
        last = [({0x03: "load", 0x6F: "jump", 0x67: "jump"}.get(op, "arith"), rd), *last][:3]
    return seen


def main():
    total, sizes, needed = set(), [], 0
    for k in range(60):
        seen = pairs(1000 + k)
        sizes.append(len(seen))
        if total != ALL:
            total |= seen
            needed = k + 1
    assert total == ALL, f"never: {ALL - total}"
    for key, value in (("least", min(sizes)), ("most", max(sizes)), ("programs", needed)):
        with open(os.path.join(FACTS, f"08-pairs.{key}.json"), "w") as f:
            json.dump(value, f)
    print(f"{min(sizes)} to {max(sizes)} of {len(ALL)} pairs in one program, all of them after {needed} programs")


main()
