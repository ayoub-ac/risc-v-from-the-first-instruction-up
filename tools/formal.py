"""formal.py - proves rules about rv_core with riscv-formal: python3 tools/formal.py [-j n] [-m group] [words ...]

Needs YosysHQ/riscv-formal (RISCV_FORMAL, or ~/eda/riscv/riscv-formal). Words choose the checks: reg pc_fwd insn_add imem ...
-m core puts the mistakes of tools/mutants.py into the core, one at a time, and notes which checks fail.
Results: results/formal.json, and the shortest story of each failed check in results/formal/<mistake>-<check>.json.
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

from mutants import MISTAKES, wrong

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
RF = os.environ.get("RISCV_FORMAL", os.path.expanduser("~/eda/riscv/riscv-formal"))
W = "/tmp/rvf"
OBJDUMP = os.path.expanduser(os.environ.get("RV_GCC", "~/Xilinx/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf-gcc"))[:-3] + "objdump"
OWN = ("imem", "dmem", "traps")
# for a mistake: all rules about the order and the registers, and one instruction of each kind
FEW = ("reg", "pc_fwd", "pc_bwd", "liveness", "unique", "causal", "ill", *OWN, *("insn_" + x for x in "add addi lui lbu lh lw sb sw beq jal jalr mulh divu".split()))
SHOW = "rvfi_valid rvfi_insn rvfi_trap rvfi_intr rvfi_pc_rdata rvfi_pc_wdata rvfi_rs1_addr rvfi_rs1_rdata rvfi_rs2_addr rvfi_rs2_rdata rvfi_rd_addr rvfi_rd_wdata rvfi_mem_addr " \
       "rvfi_mem_rmask rvfi_mem_wmask rvfi_mem_rdata rvfi_mem_wdata i_ready d_ready irq".split()


def text(*path):
    return open(os.path.join(BOOK, *path), encoding="utf-8").read()


def prepare(name, places=None):
    """A folder as riscv-formal wants it, with the core and its observer in Verilog."""
    root = f"{W}/{re.sub(r'[^a-z0-9]+', '-', name.lower())}"
    core = f"{root}/cores/rv_core"
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(core)
    for x in ("checks", "insns"):
        shutil.copytree(f"{RF}/{x}", f"{root}/{x}")
    src = {n: text("rtl", n + ".vhd") for n in ("rv_pkg", "rv_alu", "rv_csr", "rv_core")}
    if places:
        src[places[0]] = wrong(src[places[0]], name, places[1:])
    part = {n: re.search(rf"-- \[{n}\n(.*?)-- \]{n}", text("formal", "observer.vhd"), re.S)[1] for n in ("ports", "block")}
    head, body = src["rv_core"].split("trace    : out trace_t\n", 1)
    body, end = body[:body.rindex("end architecture;")], "end architecture;\n"
    src["rv_core"] = head + "trace    : out trace_t;\n" + part["ports"] + body + part["block"] + end
    src["rv_muldiv"] = text("formal", "rv_muldiv_easy.vhd")
    for n, t in src.items():
        open(f"{core}/{n}.vhd", "w").write(t)
    files = " ".join(f"{core}/{n}.vhd" for n in ("rv_pkg", "rv_alu", "rv_csr", "rv_muldiv", "rv_core"))
    subprocess.run(["yosys", "-m", "ghdl", "-q", "-p", f"ghdl --std=08 {files} -e rv_core; write_verilog -norename {core}/rv_core.v"], check=True, capture_output=True)
    shutil.copy(f"{BOOK}/formal/wrapper.sv", core)
    shutil.copy(f"{BOOK}/formal/checks.cfg", core)
    subprocess.run([sys.executable, "../../checks/genchecks.py"], cwd=core, check=True, capture_output=True)
    own = text("formal", "own.sby").replace("RF/", root + "/").replace("CORE/", core + "/")
    for x in OWN:
        open(f"{core}/checks/{x}.sby", "w").write(own)
    return core


def signals(vcd):
    """The signals of SHOW in the wrapper, one value for each cycle."""
    names, now, out, scope = {}, {}, {n: [] for n in SHOW}, []
    for line in open(vcd):
        w = line.split()
        if not w:
            continue
        if w[0] == "$scope":
            scope.append(w[2])
        elif w[0] == "$upscope":
            scope.pop()
        elif w[0] == "$var" and scope and scope[-1] in ("wrapper", "w") and w[4] in SHOW:
            names.setdefault(w[3], []).append(w[4])
        elif w[0][0] == "#" and int(w[0][1:]) % 10 == 5:
            for n in SHOW:
                out[n].append(now.get(n, 0))
        elif w[0][0] in "01b":
            v, code = (w[0][1:], w[1]) if w[0][0] == "b" else (w[0][0], w[0][1:])
            for n in names.get(code, []):
                now[n] = int(v.replace("x", "0"), 2)
    return out


def assembler(words):
    """Instruction words as text, from GNU objdump."""
    f = f"{W}/words.bin"
    open(f, "wb").write(b"".join(x.to_bytes(4, "little") for x in words))
    out = subprocess.run([OBJDUMP, "-D", "-b", "binary", "-m", "riscv:rv32", "-M", "no-aliases", f], capture_output=True, text=True, check=True).stdout
    lines = [x.split("\t", 2) for x in out.split("\n") if re.match(r"\s*[0-9a-f]+:\t", x)]
    return [re.sub(r"\s+#.*|\s*<.*", "", x[2]).replace("\t", " ") if len(x) > 2 else f".word 0x{w:08x}" for x, w in zip(lines, words)]


def stories():
    """results/formal/*.json: adds the finished instructions, one line each."""
    for f in glob.glob(f"{BOOK}/results/formal/*.json"):
        s = json.load(open(f))
        if "story" in s:
            continue
        at = [k for k, v in enumerate(s["rvfi_valid"]) if v and k]
        g = lambda n, k: s["rvfi_" + n][k]  # noqa: E731
        s["story"] = [{"cycle": k, "text": t, **{n: g(n, k) for n in ("pc_rdata", "pc_wdata", "rs1_addr", "rs1_rdata", "rs2_addr", "rs2_rdata", "rd_addr", "rd_wdata", "trap", "intr", "mem_addr", "mem_rmask", "mem_wmask", "mem_rdata", "mem_wdata")}}
                      for k, t in zip(at, assembler([s["rvfi_insn"][k] for k in at]))]
        json.dump(s, open(f, "w"), separators=(",", ":"))


def check(core, name, again=True):
    d = f"{core}/checks"
    task = [name] if name in OWN else []
    t = time.time()
    p = subprocess.run(["nice", "-n", "19", "sby", "-f", f"{name}.sby", *task], cwd=d, capture_output=True, text=True)
    end = re.search(r"DONE \((\w+)", p.stdout)
    step = re.search(r"failed assertion .* step (\d+)", p.stdout)
    r = {"result": end[1] if end else "ERROR", "seconds": round(time.time() - t), **({"step": int(step[1])} if step else {})}
    if r["result"] == "ERROR" and again:
        return check(core, name, False)
    if r["result"] == "ERROR":
        print("\n".join(x[:300] for x in p.stdout.split("\n") if "ERROR" in x)[:900])
    vcd = sorted(glob.glob(f"{d}/{name}{'_' + name if task else ''}/engine_0/trace*.vcd"))
    return r, vcd[0] if vcd else None


def main():
    args = sys.argv[1:]
    if args == ["stories"]:
        return stories()
    jobs = int(args.pop(args.index("-j") + 1)) if "-j" in args else 4
    group = args.pop(args.index("-m") + 1) if "-m" in args else None
    words = [x for x in args if x not in ("-j", "-m")]
    path = f"{BOOK}/results/formal.json"
    done = json.load(open(path)) if os.path.exists(path) else {}
    os.makedirs(f"{BOOK}/results/formal", exist_ok=True)
    versions = {"none": None} if not group else {n: p for n, p in MISTAKES[group].items() if p[0] in ("rv_core", "rv_csr", "rv_pkg")}
    if group and any(w in n for n in versions for w in words):
        versions = {n: p for n, p in versions.items() if any(w in n for w in words)}
        words = []
    bad = 0
    for name, places in versions.items():
        core = prepare(name, places)
        every = sorted(re.sub(r"_ch0", "", os.path.basename(x)[:-4]) for x in glob.glob(f"{core}/checks/*.sby"))
        pick = [x for x in every if (not words or x in words) and (not group or words or x in FEW)]
        file = lambda x: x if os.path.exists(f"{core}/checks/{x}.sby") else x + "_ch0"  # noqa: E731
        with ThreadPoolExecutor(jobs) as pool:
            for x, (r, vcd) in zip(pick, pool.map(lambda x: check(core, file(x)), pick)):
                done.setdefault(name, {})[x] = r
                if group is None:
                    print(f"{x:14} {r['result']} {r['seconds']} s", flush=True)
                    bad += r["result"] != "PASS"
                elif vcd and r["result"] == "FAIL":
                    json.dump(signals(vcd), open(f"{BOOK}/results/formal/{os.path.basename(os.path.dirname(os.path.dirname(core)))}-{x}.json", "w"), separators=(",", ":"))
        if group:
            print(f"{name}: {', '.join(x + (':%d' % r['step'] if 'step' in r else '') for x, r in done[name].items() if r['result'] != 'PASS') or 'found by nothing'}", flush=True)
        with open(path + ".new", "w") as f:                          # never half a file
            json.dump(done, f, indent=0, sort_keys=True)
        os.replace(path + ".new", path)
    stories()
    print(f"{len(pick)} checks, {bad} not passed" if not group else "")
    sys.exit(bool(bad))


if __name__ == "__main__":
    main()
