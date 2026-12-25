"""visits.py - what the traces of the system say about its handlers, for the figures of Chapter 15: python3 tests/visits.py

Needs the traces of "run.py -c soc c-race c-monitor". Results: results/visits/c-monitor.json: [first cycle, last cycle, cause] of each visit,
and results/visits/lost.json: the instructions around the first count that is lost.
"""
import json
import os

BOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
WORK = os.environ.get("RV_WORK", "/tmp/rv")
MRET, MCAUSE = "30200073", 0x34202073


def lines(name):
    with open(os.path.join(WORK, "soc", name + ".trace")) as f:
        return [x.split() for x in f]


def handler(name):
    """The address of the handler: what the first csrw mtvec wrote."""
    x = [0] * 32
    for w in lines(name):
        i = int(w[1], 16)
        if i & 0xFFF0707F == 0x30501073:
            return x[i >> 15 & 31]
        for p in w[2:]:
            if p[0] == "x":
                n, v = p[1:].split("=")
                x[int(n)] = int(v.replace("X", "0"), 16)


def main():
    out = os.path.join(BOOK, "results", "visits")
    os.makedirs(out, exist_ok=True)
    entry, visits, start, cause = handler("c-monitor"), [], None, None
    for w in lines("c-monitor"):
        if int(w[0], 16) == entry:
            start = int(w[-1][1:])
        elif int(w[1], 16) & 0xFFFFF07F == MCAUSE:
            cause = w[2].split("=")[1]
        elif w[1] == MRET:
            visits.append([start, int(w[-1][1:]), cause])
    json.dump(visits, open(os.path.join(out, "c-monitor.json"), "w"), separators=(",", ":"))
    entry, t, shared = handler("c-race"), lines("c-race"), None
    for k, w in enumerate(t):
        if int(w[0], 16) == entry and int(t[k - 1][1], 16) & 0x707F == 0x2003:                  # directly behind a load
            end = next(j for j in range(k, len(t)) if t[j][1] == MRET)
            back = next(j for j in range(end, len(t)) if int(t[j][1], 16) & 0x707F == 0x2023)    # the store of the program
            store = next(x for x in t[back] if x[0] == "m")
            part = [[*x[:2], next((p for p in x[2:] if p[0] in "xm"), ""), int(x[-1][1:]), k <= j <= end] for j, x in enumerate(t) if k - 1 <= j <= back]
            json.dump({"at": store[1:9], "lines": part}, open(os.path.join(out, "lost.json"), "w"), indent=0)
            break
    print(f"{len(visits)} visits; lost at {store}")


main()
