"""boot_facts.py - how long the boot loader works for one byte, from the trace of c-boot: python3 tests/boot_facts.py"""
import json
import os
import re
import sys

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
dis = open(f"{BOOK}/results/dis/c-boot.txt").read()
body = dis[dis.index("<get_word>:"):dis.index("<main>:")]
take = int(re.search(r"^(\w+): \w+  sw zero,0\(a2\)", body, re.M)[1], 16)       # the byte leaves the FIFO
ask = int(re.search(r"^(\w+): \w+  lw a5,0\(a2\)", body, re.M)[1], 16)          # is there another one?
work, start = [], None
for line in open(os.path.join(os.environ.get("RV_WORK", "/tmp/rv"), "soc", "c-boot.trace")):
    pc, at = int(line[:8], 16), int(line.rsplit("@", 1)[1])
    if pc == take:
        start = at
    elif pc == ask and start:
        if at - start < 1000:                  # not the time between two frames
            work.append(at - start + 1)
        start = None
print(len(work), "bytes,", min(work), "to", max(work), "cycles")
json.dump({"bytes": len(work), "least": min(work), "most": max(work)}, open(f"{BOOK}/results/facts/16-byte.json", "w"))
