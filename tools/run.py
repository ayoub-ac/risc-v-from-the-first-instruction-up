"""run.py - runs programs on the cores of the book and compares every instruction with the model in Python.

    python3 tools/run.py [-c single,pipe] [program ...] [-j 8] [-b]        -b: only compile

Programs: tests/programs.py. Results: results/run.json.
"""
import concurrent.futures
import glob
import json
import os
import re
import subprocess
import sys

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path[:0] = [os.path.join(BOOK, "tests"), os.path.join(BOOK, "tools")]
from iss import Iss, sx  # noqa: E402
from load import frame  # noqa: E402
from programs import CORES, PROGRAMS, X  # noqa: E402
from randprog import far, program  # noqa: E402

WORK = os.environ.get("RV_WORK", "/tmp/rv")
GCC = os.path.expanduser(os.environ.get("RV_GCC", "~/Xilinx/2025.2/gnu/riscv/lin/bin/riscv64-unknown-elf-gcc"))
RTOS = os.path.expanduser(os.environ.get("RV_RTOS", "~/eda/riscv/FreeRTOS-Kernel"))
TESTS = os.path.expanduser(os.environ.get("RV_TESTS", "~/eda/riscv/riscv-tests"))


def sh(cmd, cwd=None, timeout=60):
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, errors="replace", timeout=timeout)


def where(path):
    return path.replace("RISCV_TESTS", TESTS) if "RISCV_TESTS" in path else os.path.join(BOOK, path)


def frames(app, kinds):
    """What a PC sends to the boot loader, one line of hexadecimal bytes for each prompt: right and damaged."""
    for kind in kinds:
        f = bytearray(frame(app))
        if kind == "flip":
            f[len(f) // 2] ^= 0x10
        elif kind == "lost":
            del f[len(f) // 2]
        elif kind == "size":
            f[3] = 0xFF
        yield f.hex(" ") + "\n"


def build(name, out=None):
    """Compiles a program: name.elf, name.bin and name.hex, one word per line."""
    p, main = PROGRAMS[name], out is None
    out = out or os.path.join(WORK, "prog", name)
    if "random" in p:
        if p.get("own"):                                       # every second multiplication or division becomes a dot4
            words = program(p["random"], True)
            muls = [k for k, w in enumerate(words) if w & 0xFE00007F == 0x02000033]
            for k in muls[::2]:
                words[k] = words[k] & 0x01FF8F80 | 0x0B
        else:
            words = far(p["random"]) if p.get("far") else program(p["random"], p.get("m", False), p.get("traps", False), "irqs" in p)
        open(out + ".bin", "wb").write(b"".join(w.to_bytes(4, "little") for w in words))
        open(out + ".hex", "w").writelines(f"{w:08x}\n" for w in words)
        return None
    src = [where(s) for s in p["src"]] + [s.replace("RTOS", RTOS) for s in p.get("more", [])]
    flags = [f.replace("RTOS/", RTOS + "/").replace("-Isw/", f"-I{BOOK}/sw/") for f in p.get("flags", [])]
    cmd = [GCC, f"-march={p['march']}", "-mabi=ilp32", "-nostdlib", "-nostartfiles", "-static", "-Wl,--build-id=none", *flags,
           f"-T{BOOK}/{p.get('ld', 'tests/env/link.ld')}", f"-I{where(p.get('env', 'tests/env'))}", f"-I{TESTS}/isa/macros/scalar",
           f"-I{BOOK}/sw", *src, *p.get("libs", []), "-o", out + ".elf"]
    r = sh(cmd)
    if r.returncode:
        return f"{name}: {r.stderr[-600:]}"
    sh([GCC.replace("gcc", "objcopy"), "-O", "binary", out + ".elf", out + ".bin"])
    if main and name.startswith(("c-", "own-", "a-", "bug-")):
        d = sh([GCC.replace("gcc", "objdump"), "-d", "-M", "no-aliases" if p.get("raw") else "numeric" if p.get("numeric") else "", out + ".elf"]
               if p.get("raw") or p.get("numeric") else [GCC.replace("gcc", "objdump"), "-d", out + ".elf"]).stdout
        os.makedirs(os.path.join(BOOK, "results", "dis"), exist_ok=True)
        with open(os.path.join(BOOK, "results", "dis", name + ".txt"), "w") as f:
            f.writelines(re.sub(r"\t", " ", re.sub(r"^\s*(\w+):\t(\w+)\s+\t", r"\1: \2  ", x)).rstrip() + "\n" for x in d.split("\n")[4:])
    image = open(out + ".bin", "rb").read()
    image += bytes(-len(image) % 4)
    if "app" in p:
        wrong = build(p["app"], out + "-app")
        if wrong:
            return wrong
        app = open(out + "-app.bin", "rb").read()
        if "frames" in p:
            open(out + ".frames", "w").writelines(frames(app, p["frames"]))
        else:
            image += bytes(0x800 - len(image)) + app
            open(out + ".bin", "wb").write(image)
    with open(out + ".hex", "w") as f:
        f.writelines(f"{int.from_bytes(image[k:k + 4], 'little'):08x}\n" for k in range(0, len(image), 4))
    return None


def bench(core):
    """Elaborates the test bench once for each core."""
    d = os.path.join(WORK, core)
    os.makedirs(d, exist_ok=True)
    tb = CORES[core].get("tb", "tb_rv")
    more = ["tests/flash_model.vhd", "tests/tb_soc.vhd"] if tb == "tb_soc" else ["rtl/rv_axil.vhd", "tests/axi_slave.vhd", "tests/tb_rv.vhd"]
    files = [os.path.join(BOOK, "rtl", f"{s}.vhd") for s in [*CORES[core]["src"], *([] if tb == "tb_soc" else X)]] + [os.path.join(BOOK, x) for x in more]
    if tb == "tb_soc":                                         # a chip has no pins for the trace: copies of two files get a port for it
        for top, changes in (("socf_top", (("in  std_logic\n  );", "in  std_logic;\n    trace    : out trace_t\n  );"), ("miso, open);", "miso, trace);"))),
                             ("board_top", (("in  std_logic);\nend", "in  std_logic;\n        trace : out trace_t);\nend"), ("miso => qspi_miso);", "miso => qspi_miso, trace => trace);")))):
            k = next(k for k, f in enumerate(files) if f.endswith(f"/{top}.vhd"))
            text = open(files[k]).read()
            for old, new in changes:
                assert text.count(old) == 1, (top, old)
                text = text.replace(old, new)
            files[k] = os.path.join(d, f"{top}.vhd")
            open(files[k], "w").write(text)
        sh(["ghdl", "-a", "--std=08", "--work=unisim", os.path.join(BOOK, "tests", "startupe2.vhd")], d)
    for cmd in (["ghdl", "-a", "--std=08", "-frelaxed", *files], ["ghdl", "-e", "--std=08", "-frelaxed", tb]):
        r = sh(cmd, d)
        if r.returncode:
            return f"{core}: {r.stderr[-1500:]}"
    return None


class OwnIss(Iss):
    """The model with the instruction dot4 (custom-0, funct3 = 0)."""

    def step(self, seen=0):
        i = int.from_bytes(self.mem[self.pc:self.pc + 4], "little")
        if i & 127 != 0x0B:
            return super().step(seen)
        a, b, pc, rd = self.x[i >> 15 & 31], self.x[i >> 20 & 31], self.pc, i >> 7 & 31
        v = sum(sx(a >> k, 8) * sx(b >> k, 8) for k in (0, 8, 16, 24)) & 0xFFFFFFFF
        if rd:
            self.x[rd] = v
        self.pc, self.count = pc + 4, self.count + 1
        return pc, i, rd, v, None, False


class FlashIss(Iss):
    """The model with a program in the flash: instructions and loads at 80000000 come from there."""

    class Memory(bytearray):
        def __getitem__(self, s):
            if isinstance(s, slice) and s.start >> 31:
                at = (s.start & 0xFFFFFF) - 0x300000
                return self.flash[at:at + 4]
            return super().__getitem__(s)

    def __init__(self, stub, flash, **o):
        super().__init__(stub, **o)
        self.mem = self.Memory(self.mem)
        self.mem.flash = flash + b"\xff" * 64

    def read(self, a, n):
        if a >> 28 == 8 and a % n == 0:
            at = (a & 0xFFFFFF) - 0x300000
            return int.from_bytes(self.mem.flash[at:at + n], "little")
        return super().read(a, n)


class BoardIss(OwnIss, FlashIss):
    """Both: the complete system."""


class Habits:
    """What a program does to a pipeline: how near it uses its results, and where it jumps."""

    def __init__(self):
        self.written, self.time, self.n, self.t = {}, {}, 0, 0
        self.near = {k: 0 for k in ("1", "2", "3", "load", "load2")}         # distance to the youngest producer; load, load2: a load at distance 1 or 2
        self.muldiv = {"mul": 0, "div": 0}
        self.jumps = {k: 0 for k in ("jal", "jalr", "back_taken", "back_not", "forward_taken", "forward_not")}

    def see(self, pc, insn, rd, after):
        op = insn & 127
        src = [x for x, used in ((insn >> 15 & 31, op not in (0x37, 0x17, 0x6F)), (insn >> 20 & 31, op in (0x63, 0x23, 0x33))) if used and x]
        d = min((self.n - self.written[x][0] for x in src if x in self.written), default=9)
        if d < 4:
            self.near[str(d)] += 1
        loads = [self.n - self.written[x][0] for x in src if self.written.get(x, (0, 0))[1] == 0x03]
        self.near["load"] += 1 in loads
        self.near["load2"] += 2 in loads and 1 not in loads
        self.t = max([self.t + 1] + [self.time[x] + 4 for x in src if x in self.time])      # without any help
        if rd:
            self.written[rd], self.time[rd] = (self.n, op), self.t
        if insn & 0xFE00007F == 0x02000033:
            self.muldiv["div" if insn >> 14 & 1 else "mul"] += 1
        if op in (0x6F, 0x67):
            self.jumps["jal" if op == 0x6F else "jalr"] += 1
        elif op == 0x63:
            self.jumps[("back" if insn >> 31 else "forward") + ("_not" if after == pc + 4 else "_taken")] += 1
        self.n += 1


class Interrupts:
    """The trace shows what the core did and in which cycle an instruction finished. Was an interrupt allowed there, and did none come too late?
    Without waits everything is exact: an instruction is in execute two cycles before it finishes, and an interrupt is taken
    four cycles before the first instruction of the handler is there."""

    def __init__(self, iss, exact, lines=True):
        self.lines, self.maybe, self.start, self.spent = lines, [], 0, []                   # spent: cycles in the handler
        self.iss, self.exact, self.up, self.count, self.latency, self.late = iss, exact, {}, 0, [], 0
        self.off = {}                                                  # the last cycle in which an interrupt was switched off
        self.bus, self.stores = [], []                                 # what the memory got, and what the program has stored

    def unseen(self, pc, reads_cause, value):
        """On the complete system nobody sees the lines: any interrupt that is enabled may come. mcause says later which one it was."""
        if pc != self.iss.pc and pc == self.iss.csr[0x305]:
            self.maybe = [k for k in (3, 7, 11) if self.iss.enabled(k)]
            if not self.maybe:
                return "the core has taken an interrupt, and the model says that none was allowed"
            self.iss.interrupt(self.maybe[0])
            self.count += 1
        if reads_cause and self.maybe:
            if value >> 31 != 1 or value & 15 not in self.maybe:
                return f"mcause is {value:08X}, enabled were {self.maybe}"
            self.iss.csr[0x342], self.maybe = value, []
        return None

    def before(self, pc, insn, value, finished):
        """Before an instruction is compared: its address, what it writes and the cycle in which it finished."""
        iss, reads_cause = self.iss, insn & 0xFFFFF07F == 0x34202073
        if pc != iss.pc and pc == iss.csr[0x305]:
            self.start = finished
        elif insn == 0x30200073 and self.start:
            self.spent.append(finished - self.start + 1)
            self.start = 0
        if self.lines is False:
            return self.unseen(pc, reads_cause, value)
        if pc != iss.pc and pc == iss.csr[0x305]:
            high = [k for k in (11, 3, 7) if iss.enabled(k) and self.up.get(k, finished) < finished - 6]            # the first one wins
            if not self.exact and reads_cause and value & 15 in high:
                high = [value & 15]                                    # with waits nobody knows the exact cycle
            if not high:
                return f"the core has taken an interrupt, and the model says that none was allowed ({self.up}, cycle {finished})"
            if self.up[high[0]] > self.off.get(high[0], 0):
                self.latency.append(finished - 6 - self.up[high[0]])
            iss.interrupt(high[0])
            self.count += 1
        self.off.update({k: finished for k in (3, 7, 11) if not iss.enabled(k)})
        waiting = [k for k, n in self.up.items() if iss.enabled(k) and n < finished - 2 and insn & 0xFE00007F != 0x02000033]
        self.late = self.late + 1 if waiting else 0
        if self.late > (0 if self.exact else 3):
            return f"interrupt {waiting} was high and enabled, and {pc:08X} was executed (cycle {finished})"
        if insn & 0x7F == 0x23 and iss.x[insn >> 15 & 31] == 0x40000000 and insn >> 7 & 31 == 8:
            self.up.pop(iss.x[insn >> 20 & 31] & 15, None)             # the program answers
        return None


def one(core, name):
    d, prog = os.path.join(WORK, core), os.path.join(WORK, "prog", name)
    trace = os.path.join(d, name + ".trace")
    cycles = PROGRAMS[name].get("cycles", 100_000)
    soc = CORES[core].get("tb") == "tb_soc"
    text = os.path.join(BOOK, "tests", "expect", name)                                 # .in: what is sent, .txt: what must come
    more = [f"-gAW={CORES[core].get('aw', 14)}", f"-gTEXT_O={trace[:-6]}.txt", *([f"-gTEXT_I={text}.in"] if os.path.exists(text + ".in") else []),
            *([f"-gTEXT_I={prog}.frames", "-gRAW=true"] if "frames" in PROGRAMS[name] else [])] if soc else [
        f"-gCORE={core}", f"-gWAITS={CORES[core].get('waits', 0)}", f"-gIRQS={PROGRAMS[name].get('irqs', 0)}"]
    cache = CORES[core].get("flash")
    if cache:
        more += [f"-gFLASH={prog}.hex", f"-gLW={cache[0]}", f"-gWW={cache[1]}", *["-gBOARD=true"][:CORES[core].get("board", 0)]]
        stub = os.path.join(WORK, "prog", PROGRAMS[name].get("stub", "a-stub"))
    r = sh(["ghdl", "-r", "--std=08", "-frelaxed", "tb_soc" if soc else "tb_rv", f"-gHEX={stub if cache else prog}.hex", f"-gTRACE={trace}", f"-gCYCLES={cycles}", *more,
            "--ieee-asserts=disable", *["--max-stack-alloc=0"][:soc]], d, 1500 if cache else 170)
    log = r.stdout + r.stderr
    m = re.search(r"exit (\w+) after (\d+) instructions, (\d+) cycles", log)
    if not m:
        return core, name, {"ok": False, "why": log[-300:]}
    res = {"exit": int(m[1], 16), "insns": int(m[2]), "cycles": int(m[3])}
    if cache:                                                  # lines for the cache, and single words for loads
        reads, size = (int(x) for x in re.search(r"flash (\d+) reads (\d+) bytes", log).groups())
        line = 4 << cache[1]
        res["lines"] = round((size - 4 * reads) / (line - 4))
        res["loads"] = reads - res["lines"]
    if name.startswith(("a-", "c-average")) and not {"late", "tb"} & set(CORES[core]):          # the first lines for the book
        os.makedirs(os.path.join(BOOK, "results", "trace"), exist_ok=True)
        with open(os.path.join(BOOK, "results", "trace", f"{core}-{name}.txt"), "w") as f:
            f.writelines(open(trace).readlines()[:120])
    c = CORES[core]
    ops, kinds, habits = {}, set(), Habits()
    image, o = open(prog + ".bin", "rb").read(), dict(m_ext=c["m"], zicsr=c["csr"], size=4 << c.get("aw", 14) if soc else 1 << 17, soc=soc)
    iss = (BoardIss if c.get("own") else FlashIss)(open(stub + ".bin", "rb").read(), image, **o) if cache else OwnIss(image, **o) if c.get("own") else Iss(image, **o)
    irqs = Interrupts(iss, not c.get("waits") and not c.get("late"), not soc) if soc or PROGRAMS[name].get("irqs") else None
    n = -1
    for line in open(trace):
        w = line.split()
        if w[0] == "up":
            irqs.up[int(w[1])] = int(w[2])
            continue
        if w[0] == "bus":
            irqs.bus.append(w[1])
            continue
        n += 1
        if iss.exit is not None:            # what still was in the pipeline
            break
        cycle = int(w.pop()[1:]) if irqs else 0
        seen = next((int(x.split("=")[1].replace("X", "0"), 16) for x in w if x[0] == "x"), 0)       # an unknown value fails in the comparison
        wrong = irqs and irqs.before(int(w[0], 16), int(w[1], 16), seen, cycle)
        if wrong:
            return core, name, {**res, "ok": False, "why": f"instruction {n}: {wrong}"}
        pc, insn, rd, v, store, trap = iss.step(seen)
        ops[insn & 127] = ops.get(insn & 127, 0) + 1
        habits.see(pc, insn, rd, iss.pc)
        kinds.add((insn & 127, insn >> 12 & 7 if insn & 127 not in (0x37, 0x17, 0x6F) else 0, insn >> 30 & 1 if insn & 127 == 0x33 or insn & 0x707F == 0x5013 else 0))
        want = f"{pc:08X} {insn:08X}"
        want += f" x{rd}={v:08X}" if rd else ""
        want += " trap" if trap else ""
        got = " ".join(x for x in w if x[0] != "m")
        mem = next((x for x in w if x[0] == "m"), None)
        if store:
            a, dat, size = store
            strb = ((1 << size) - 1) << (a & 3)
            rep = dat * {1: 0x01010101, 2: 0x00010001, 4: 1}[size]
            want_mem = f"m{a:08X}={rep:08X}/{strb:04b}"
        else:
            want_mem = None
        if irqs and store:
            irqs.stores.append(want_mem)
        if got != want or mem != want_mem:
            return core, name, {**res, "ok": False, "why": f"instruction {n}: core {line.strip()} | model {want} {want_mem or ''}"}
    res["insns"] = iss.count
    res["ok"] = res["exit"] == 1 and iss.exit == 1
    if not res["ok"]:
        res["why"] = f"exit {res['exit']} (test {res['exit'] >> 1}), model {iss.exit}, {iss.count} instructions"
    res["out"] = iss.out[-200:]
    if soc:
        res["out"] = open(trace[:-6] + ".txt", encoding="latin-1", newline="").read()
        want = open(text + ".txt", encoding="latin-1", newline="").read().replace("\r", "") if os.path.exists(text + ".txt") else res["out"]
        if len(want) != len(res["out"]) or any(a not in ("?", b) for a, b in zip(want, res["out"])):               # ? stands for any character
            return core, name, {**res, "ok": False, "why": f"the UART has sent {res['out']!r}"}
    if name.startswith("c-"):
        res["mix"] = {k: round(100 * sum(ops.get(o, 0) for o in v) / iss.count, 1) for k, v in
                      dict(load=[3], store=[0x23], branch=[0x63], jump=[0x67, 0x6F], arith=[0x13, 0x33, 0x37, 0x17]).items()}
        res["kinds"] = len(kinds)
    if name.startswith(("a-", "c-")):
        res["near"], res["jumps"], res["muldiv"], res["pauses"] = habits.near, habits.jumps, habits.muldiv, habits.t - habits.n
    if irqs:
        res["irqs"], res["latency"], res["spent"] = irqs.count, irqs.latency, irqs.spent if name.startswith("c-") else []
        if not soc and irqs.bus[:len(irqs.stores)] != irqs.stores:
            k = next(k for k, x in enumerate(irqs.stores) if irqs.bus[k:k + 1] != [x])
            return core, name, {**res, "ok": False, "why": f"store {k}: the memory got {irqs.bus[k:k + 1]}, the program has stored {irqs.stores[k]}"}
    res["bytes"] = os.path.getsize(prog + ".bin")
    res["cpi"] = round(res["cycles"] / res["insns"], 3)
    return core, name, res


def main():
    a = [x for x in sys.argv[1:] if x != "-b"]
    jobs = int(a[a.index("-j") + 1]) if "-j" in a else 8
    cores = a[a.index("-c") + 1].split(",") if "-c" in a else list(CORES)
    names = [x for i, x in enumerate(a) if x not in ("-j", "-c") and (i == 0 or a[i - 1] not in ("-j", "-c"))]
    todo = [n for n in PROGRAMS if not names or any(n.startswith(x) for x in names) or n in ("a-stub", "c-boot-f")]
    os.makedirs(os.path.join(WORK, "prog"), exist_ok=True)
    path = os.path.join(BOOK, "results", "run.json")
    done = json.load(open(path)) if os.path.exists(path) else {}
    bad = 0
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for e in [*pool.map(build, todo), *pool.map(bench, cores)]:
            if e:
                print(e)
                bad += 1
        if bad or "-b" in sys.argv:
            sys.exit(bool(bad))
        pairs = [(c, n) for c in cores for n in todo if set(PROGRAMS[n].get("needs", [])) <= set(CORES[c]["has"])
                 and not ("irqs" in PROGRAMS[n] and "tb" in CORES[c])]            # these need the test bench that plays the timer
        for core, name, r in pool.map(lambda p: one(*p), pairs):
            done[f"{core}/{name}"] = r
            if not r["ok"]:
                bad += 1
                print(f"FAIL {core}/{name}: {r['why']}")
    with open(path + ".new", "w") as f:                          # never half a file
        json.dump(done, f, indent=0, sort_keys=True)
    os.replace(path + ".new", path)
    ran = [done[f"{c}/{n}"] for c, n in pairs]
    print(f"{len(pairs)} runs, {len(pairs) - bad} passed, {sum(r.get('insns', 0) for r in ran)} instructions compared")
    sys.exit(bool(bad))


main()
