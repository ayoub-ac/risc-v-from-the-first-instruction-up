"""bugs.py - the evidence for Chapter 22: python3 tests/bugs.py -> results/bugs/NN.txt (output or trace of the program with its mistake)"""
import json
import os
import re
import shutil
import subprocess
import sys

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tools"))
from mutants import MISTAKES, wrong  # noqa: E402

CORE = {2: ("single", "B format: bit 11 forgotten"), 7: ("core", "nobody waits for the divider"), 8: ("core", "older value wins"), 11: ("trap", "the interrupted store is sent")}
W = "/tmp/bugs"


def run(folder, name):
    env = {**os.environ, "RV_WORK": f"{W}/work"}
    p = subprocess.run([sys.executable, "tools/run.py", "-c", "bugs", name, "-j", "2"], cwd=folder, env=env, capture_output=True, text=True)
    r = json.load(open(f"{folder}/results/run.json")) if os.path.exists(f"{folder}/results/run.json") else {}
    return p.stdout + p.stderr, r


os.makedirs(f"{BOOK}/results/bugs", exist_ok=True)
log, res = run(BOOK, "bug-")
print(log)
for k, v in res.items():
    if k.startswith("bugs/") and v.get("out"):
        open(f"{BOOK}/results/bugs/{k[9:]}.txt", "w").write(v["out"])
for n, (group, name) in CORE.items():
    file, *places = MISTAKES[group][name]
    d = f"{W}/{n}"
    shutil.rmtree(d, ignore_errors=True)
    for x in ("rtl", "tests", "tools", "sw"):
        shutil.copytree(f"{BOOK}/{x}", f"{d}/{x}")
    os.makedirs(f"{d}/results")
    src = open(f"{BOOK}/rtl/{file}.vhd", encoding="utf-8").read()
    open(f"{d}/rtl/{file}.vhd", "w", encoding="utf-8").write(wrong(src, name, places))
    log, _ = run(d, f"bug-{n:02}")
    why = re.search(r"FAIL.*", log)
    lines = open(f"{W}/work/bugs/bug-{n:02}.trace").read().split("\n")
    sent = open(f"{W}/work/bugs/bug-{n:02}.txt", encoding="latin-1").read()
    print(n, why[0][:200] if why else log[-300:], "\n   ", "\n    ".join(lines[:16]), "\n    sent:", sent[:200])
    open(f"{BOOK}/results/bugs/{n:02}-trace.txt", "w").write("\n".join(lines[:40]) + "\n")
    open(f"{BOOK}/results/bugs/{n:02}.txt", "w").write(sent)
