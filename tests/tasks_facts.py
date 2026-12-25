"""tasks_facts.py - who runs when? From the traces of tools/run.py -c tasks c-tasks c-rtos: python3 tests/tasks_facts.py
results/visits/c-tasks.json: [first cycle, last cycle, task]; results/facts/19-*.json: sizes and the moments at which the light changes"""
import json
import os
import re
import subprocess

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
W = os.environ.get("RV_WORK", "/tmp/rv")
G = os.path.expanduser("~/Xilinx/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf-")
nm = lambda n: {x.split()[-1]: int(x.split()[0], 16) for x in subprocess.run([G + "nm", f"{W}/prog/{n}.elf"], capture_output=True, text=True).stdout.splitlines() if len(x.split()) == 3}  # noqa: E731


def lines(name):
    for x in open(f"{W}/tasks/{name}.trace"):
        w = x.split()
        yield int(w[0], 16), int(w[1], 16), {y.split("=")[0]: y.split("=")[1] for y in w[2:] if "=" in y}, int(w[-1][1:])


def visits(name):
    """Which task runs when, and how exact the light is."""
    s = nm(name)
    stacks = sorted((s[f"{n}_stack" if n == "idle" else f"stack_{n}"], n) for n in ("light", "primes", "report", "idle"))
    out, start, now, lights, sp = [], None, None, [], 0
    for pc, insn, effect, at in lines(name):
        if pc == s["kernel_trap"] and now:
            out.append([start, at, now])
        if insn == 0x30200073:                     # mret
            start, now = at, [n for a, n in stacks if a < sp][-1]
        if "x2" in effect:
            sp = int(effect["x2"], 16)
        lights += [at for a in effect if a in ("m10000008", "m1000000C")]
    json.dump(out, open(f"{BOOK}/results/visits/{name}.json", "w"))
    gaps = [b - a for a, b in zip(lights, lights[1:]) if b < 24 * 5000]
    last = 24 * 5000                               # the first 24 ticks
    share = {n: round(100 * sum(min(b, last) - a for a, b, w in out if w == n and a < last) / last) for n in ("light", "primes", "report", "idle")}
    found = re.findall(r"tick (\d+): (\d+) primes", json.load(open(f"{BOOK}/results/run.json"))[f"tasks/{name}"]["out"])
    print(name, "the light changes after", min(gaps), "to", max(gaps), "cycles;", share, found)
    return {"least": min(gaps), "most": max(gaps), "found": int(found[-1][1]), **share}


os.makedirs(f"{BOOK}/results/visits", exist_ok=True)
turn, prio = visits("c-tasks-turn"), visits("c-tasks")
ends = lambda n: sum(int(x) for x in re.findall(r"^\s*(\d+)\s+(\d+)", subprocess.run([G + "size", f"{W}/prog/{n}.elf"], capture_output=True, text=True).stdout, re.M)[0])  # noqa: E731
rtos = []
for pc, insn, effect, at in lines("c-rtos"):
    rtos += [at for a in effect if a in ("m10000008", "m1000000C")]
rgaps = [b - a for a, b in zip(rtos, rtos[1:])]
print("rtos: the light changes after", min(rgaps), "to", max(rgaps), "cycles; bytes", ends("c-tasks"), ends("c-rtos"))
json.dump({"turn": turn, "prio": prio, "rleast": min(rgaps), "rmost": max(rgaps), "size": ends("c-tasks"), "rsize": ends("c-rtos")}, open(f"{BOOK}/results/facts/19-tasks.json", "w"))
