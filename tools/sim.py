"""sim.py - runs the tests of the book in WSL with GHDL and cocotb.

    python3 tools/sim.py [name ...] [-j 4]

tests/catalog.py says which files and generics belong to a test module. Results: results/sim.json,
results/facts/*.json (numbers in the text) and results/waves/*.json (figures).
"""
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tests"))
from catalog import RUNS  # noqa: E402
from mutants import MISTAKES, wrong  # noqa: E402

CHILD = """
import json, sys
from cocotb_tools.runner import get_runner
o = json.loads(sys.argv[1])
sys.path.insert(0, o["tests"])
r = get_runner("ghdl")
r.build(sources=o["src"], hdl_toplevel=o["top"], build_args=["--std=08", "-frelaxed"], always=True, build_dir=o["dir"])
r.test(hdl_toplevel=o["top"], test_module=o["test"], parameters=o["gen"], test_args=["--std=08", "-frelaxed"], build_dir=o["dir"],
       test_dir=o["dir"], results_xml="results.xml", seed=1, plusargs=o.get("plus", []), extra_env=o["env"])
"""


def vhdl_bench(name, run):
    """A test bench in plain VHDL: it ends with "finish" or with a failed assertion."""
    d = tempfile.mkdtemp(prefix=f"sim-{name}-")
    files = [os.path.join(BOOK, "rtl", s) for s in run["src"]] + [os.path.join(BOOK, "tests", run["tb"] + ".vhd")]
    p = None
    for cmd in (["ghdl", "-a", "--std=08", *files], ["ghdl", "-e", "--std=08", run["tb"]], ["ghdl", "-r", "--std=08", run["tb"], *[f"-g{k}={v}" for k, v in run.get("gen", {}).items()]]):
        p = subprocess.run(cmd, cwd=d, capture_output=True, text=True, timeout=100)
        if p.returncode and not run.get("must_fail"):
            print(f"FAIL {name}: {(p.stdout + p.stderr)[-400:]}")
            break
    shutil.rmtree(d, ignore_errors=True)
    ok = (p.returncode == 0) != bool(run.get("must_fail"))
    return name, {"passed": [run["tb"]] if ok else [], "failed": [] if ok else [run["tb"]], "log": (p.stdout + p.stderr).replace(BOOK + "/", "").strip()[-300:]}


def one(name):
    run = RUNS[name]
    prog = run.get("env", {}).get("PROG")
    if prog and not os.path.exists(f"/tmp/rv/prog/{prog}.hex"):
        subprocess.run([sys.executable, os.path.join(BOOK, "tools", "run.py"), "-c", "soc" if run["top"] == "rv_soc" else "single", prog], capture_output=True)
    if "tb" in run:
        return vhdl_bench(name, run)
    d = tempfile.mkdtemp(prefix=f"sim-{name}-")
    src = [os.path.join(BOOK, "rtl", s) for s in run["src"]]
    for mistake in run.get("mistakes", []):                                        # a core that is wrong on purpose
        file, *places = MISTAKES["core"][mistake]
        k = next(k for k, s in enumerate(src) if s.endswith(f"/{file}.vhd"))
        text = open(src[k], encoding="utf-8").read()
        src[k] = os.path.join(d, f"{file}.vhd")
        open(src[k], "w", encoding="utf-8").write(wrong(text, mistake, places))
    o = {"src": src, "top": run["top"], "test": run["test"], "gen": run.get("gen", {}),
         "dir": d, "plus": run.get("plus", []), "tests": os.path.join(BOOK, "tests"), "env": {"BOOK_OUT": os.path.join(BOOK, "results"),
                         "COCOTB_ANSI_OUTPUT": "0", **run.get("env", {})}}
    p = subprocess.run([sys.executable, "-c", CHILD, json.dumps(o)], capture_output=True, text=True, timeout=run.get("timeout", 100), cwd=d)
    log = p.stdout + p.stderr
    ok, bad = [], []
    xml = os.path.join(d, "results.xml")
    if os.path.exists(xml):
        for c in ET.parse(xml).iter("testcase"):
            if list(c.iter("skipped")):
                continue
            (bad if list(c.iter("failure")) or list(c.iter("error")) else ok).append(c.get("name"))
    if not ok and not bad:
        bad.append("did not run")
    if bad:
        keep = [x for x in log.splitlines() if re.search(r"rror|assert|\.vhd:", x)]
        print(f"FAIL {name}: {', '.join(bad)}\n  " + "\n  ".join(x.strip()[:220] for x in keep[-5:]), flush=True)
    shutil.rmtree(d, ignore_errors=True)
    return name, {"passed": ok, "failed": bad}


def main():
    args = sys.argv[1:]
    jobs = int(args[args.index("-j") + 1]) if "-j" in args else 4
    names = [a for i, a in enumerate(args) if a != "-j" and (i == 0 or args[i - 1] != "-j")]
    todo = [n for n in RUNS if not names or any(n.startswith(x) for x in names)]
    path = os.path.join(BOOK, "results", "sim.json")
    done = json.load(open(path)) if names and os.path.exists(path) else {}
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for name, r in pool.map(one, todo):
            done[name] = r
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w") as f:                          # never half a file
        json.dump(done, f, indent=0, sort_keys=True)
    os.replace(path + ".new", path)
    now = [done[n] for n in todo]
    print(f"{len(todo)} runs: {sum(len(r['passed']) for r in now)} tests passed, {sum(len(r['failed']) for r in now)} failed")
    sys.exit(any(r["failed"] for r in now))


main()
