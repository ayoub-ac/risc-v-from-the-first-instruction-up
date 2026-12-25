"""synth.py - builds designs with Vivado in WSL and keeps the numbers: python3 tools/synth.py [name ...] [-j 1]   ("new": only what has no result yet)

Results: results/synth.json and results/reports/<name>/*.rpt. A name that starts with "=" must match exactly.
"""
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tests"))
from builds import BUILDS, PART  # noqa: E402

HOME = os.path.expanduser("~")
VIVADO = os.path.expanduser(os.environ.get("VIVADO", "~/Xilinx/2025.2/Vivado"))


def one(name):
    b, t = BUILDS[name], time.time()
    d = tempfile.mkdtemp(prefix=f"viv-{name}-")
    gens = " ".join(f"{k}={x}" for k, x in b["gen"].items())
    files = " ".join(os.path.join(BOOK, "rtl", s) for s in b["src"])
    xdc = os.path.join(BOOK, "rtl", b["xdc"]) if b.get("xdc") else ""
    env = {"HOME": HOME, "PATH": f"{VIVADO}/bin:/usr/bin:/bin", "LC_ALL": "en_US.UTF-8"}
    for var, folder in (("LOCPATH", f"{HOME}/.locale"), ("LD_LIBRARY_PATH", f"{HOME}/vivado-libs")):  # only where the system lacks them
        if os.path.isdir(folder):
            env[var] = folder
    cmd = ["nice", "vivado", "-mode", "batch", "-nojournal", "-log", "v.log", "-source", os.path.join(BOOK, "tools", "build.tcl"), "-tclargs", b["top"], str(b["period"]), b.get("part", PART), d, gens, files, xdc]
    for attempt in range(3):
        try:
            p = subprocess.run(cmd, cwd=d, env=env, capture_output=True, text=True, timeout=b.get("timeout", 400))
        except subprocess.TimeoutExpired:
            continue
        if "@@ DONE 1" in p.stdout or re.search(r"^ERROR", p.stdout, re.M):
            break
        print(f"{name}: attempt {attempt + 1} ended with {p.returncode}", flush=True)
    r = {"period": b["period"], "part": b.get("part", PART), "gen": b["gen"]}
    for line in re.findall(r"^@@ (.*)$", p.stdout, re.M):
        w = line.split()
        for k, x in zip(w[::2], w[1::2]):
            r[k.lower()] = float(x) if re.fullmatch(r"-?\d*\.\d+", x) else int(x) if x.isdigit() else x
    r["luts"] = {m[0]: [m[1], m[2]] for m in re.findall(r"^@L (\S+) (\S+) (\S+)$", p.stdout, re.M)[:6]}
    rep = os.path.join(BOOK, "results", "reports", name)
    if not r.pop("done", 0):
        errors = re.findall(r"^(?:ERROR|CRITICAL).*$", p.stdout, re.M)
        print(f"FAIL {name}: " + " | ".join(e[:200] for e in errors[:3]) + ("" if errors else p.stdout[-300:]), flush=True)
        shutil.rmtree(d, ignore_errors=True)
        return name, None
    use = open(f"{d}/utilization.rpt").read()
    for key, row in (("lut", r"Slice LUTs\*?"), ("lut_logic", "  LUT as Logic"), ("lut_mem", "  LUT as Memory"), ("slices", "Slice")):
        m = re.search(rf"^\| {row}\s*\|\s*(\d+)", use, re.M)
        r[key] = int(m[1]) if m else 0
    r["bram"] = r["bram36"] + r["bram18"] / 2
    if not isinstance(r.get("wns"), float):
        r.pop("wns", None)
    if "wns" in r and b["period"]:
        r["fmax"] = round(1000 / (b["period"] - r["wns"]), 1)
    r["warnings"] = sorted({w.replace(BOOK + "/", "")[:240] for w in re.findall(r"^WARNING: (\[(?:Synth|Timing|DRC)[^\n]*)$", p.stdout, re.M)})[:8]
    os.makedirs(rep, exist_ok=True)
    for f in os.listdir(d):
        if f.endswith(".rpt"):
            text = open(os.path.join(d, f)).read()
            text = re.sub(r"^\| (Host|Date|Command) .*\n", "", text, flags=re.M)
            open(os.path.join(rep, f), "w").write(text)
    shutil.rmtree(d, ignore_errors=True)
    print(f"{name}: LUT {r['lut']} FF {r['ff']} CARRY4 {r['carry4']} SRL {r['srl']} BRAM {r['bram36']}+{r['bram18']}/2 DSP {r['dsp']} WNS {r.get('wns')} Fmax {r.get('fmax')} ({time.time() - t:.0f} s)", flush=True)
    return name, r


args = sys.argv[1:]
path = os.path.join(BOOK, "results", "synth.json")
KNOWN = [k for k, v in (json.load(open(path)) if os.path.exists(path) else {}).items() if "lut_mem" in v]
jobs = int(args[args.index("-j") + 1]) if "-j" in args else 1
names = [a for i, a in enumerate(args) if a != "-j" and (i == 0 or args[i - 1] != "-j")]
todo = [n for n in BUILDS if (names != ["new"] or n not in KNOWN) and (names == ["new"] or not names or any(n == x[1:] if x.startswith("=") else n.startswith(x) for x in names))]
path = os.path.join(BOOK, "results", "synth.json")
bad = 0
with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
    for name, r in pool.map(one, todo):
        if r is None:
            bad += 1
            continue
        done = json.load(open(path)) if os.path.exists(path) else {}
        old = done.get(name)
        if old and any(old.get(k) != r.get(k) for k in ("lut", "ff", "dsp", "wns")):
            print(f"  {name} differs from the last build: {[old.get(k) for k in ('lut', 'ff', 'dsp', 'wns')]}")
        done[name] = r
        with open(path + ".new", "w") as f:                          # never half a file
            json.dump(done, f, indent=0, sort_keys=True)
        os.replace(path + ".new", path)
print(f"{len(todo) - bad} of {len(todo)} builds")
sys.exit(bool(bad))
