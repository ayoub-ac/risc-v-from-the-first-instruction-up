"""mutants.py - puts one mistake at a time into a core and looks who finds it: python3 tools/mutants.py [single|core|trap|wait|soc] [word]

Results: results/mutants.json: for each mistake the number of programs of each group that fail.
"""
import json
import os
import re
import shutil
import subprocess
import sys

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
# name: file, a place in it, what stands there instead, and perhaps more places
# [mistakes
MISTAKES = {
    "single": {
        "x0 can be written": ("rv_single", "= '1' and insn(11 downto 7) /= \"00000\" then", "= '1' then"),
        "addi with bit 30 subtracts": ("rv_pkg", "        if i(5) = '1' or f3 = \"001\" or f3 = \"101\" then", "        if i(30) = '1' and f3 = \"000\" then c.alu := ALU_SUB; end if;\n        if i(5) = '1' or f3 = \"001\" or f3 = \"101\" then"),
        "sra shifts zeros in": ("rv_pkg", "std_logic_vector(shift_right(signed(a), N))", "std_logic_vector(shift_right(unsigned(a), N))"),
        "bltu compares signed": ("rv_pkg", "r := unsigned(a) ?< unsigned(b);", "r := signed(a) ?< signed(b);"),
        "lb without sign": ("rv_pkg", "b(7) and not k(2)", "'0' and not k(2)"),
        "sb in the wrong lane": ("rv_pkg", 'when "01"   => return std_logic_vector\'("0010");', 'when "01"   => return std_logic_vector\'("0100");'),
        "B format: bit 11 forgotten": ("rv_pkg", "x(12 downto 0) := i(31) & i(7) & i(30 downto 25)", "x(12 downto 0) := i(31) & i(31) & i(30 downto 25)"),
        "sltiu compares signed": ("rv_pkg", "(unsigned(a) ?< unsigned(b));", "(signed(a) ?< signed(b));"),
        "jalr keeps bit 0": ("rv_single", "y(31 downto 1) & '0' when taken = '1' else pc4;", "y when taken = '1' else pc4;"),
    },
    "core": {
        "no forwarding from memory stage": ("rv_core", "then return FROM_M; end if;", "then return REG; end if;"),
        "no forwarding from write back": ("rv_core", "        return FROM_W;", "        return REG;"),
        "x0 is forwarded": ("rv_core", '\n         and n /= "00000" then return FROM_M', '\n         then return FROM_M'),
        "register read before it is written": ("rv_core", "if we_w = '1' and rd_w = n then return data_w; end if;", ""),
        "no wait after a load": ("rv_core", "hazard <= '1' when valid_e = '1' and c_e.load = '1'", "hazard <= '0' when valid_e = '1' and c_e.load = '1'"),
        "older value wins": ("rv_core", "  begin                                      -- where it will be next\n      if valid_e", "  begin\n      if valid_m = '1' and we_m = '1' and rd_m = n then return FROM_W; end if;\n      if valid_e"),
        "one instruction behind a jump runs": ("rv_core", "  live_e <= valid_e and not jump_m;", "  live_e <= valid_e;"),
        "a wrong guess is not corrected": ("rv_core", "(taken xor pred_e)", "(taken and not pred_e)"),
        "jalr keeps bit 0": ("rv_core", "sum_e(31 downto 1) & '0' when taken = '1' else", "sum_e when taken = '1' else"),
        "a wait stops a jump": ("rv_core", "        if jump_m = '1' then ", "        if jump_m = '1' and hold_d = '0' then "),
        "a waiting branch guesses": ("rv_core", "  guess <= valid_d and i_ready and not hold_d\n", "  guess <= valid_d and i_ready\n",
                                     "        elsif i_ready = '1' and hold_d = '0' then\n", "        elsif guess = '1' then\n          pc_f <= guess_pc; valid_d <= '0';\n        elsif i_ready = '1' and hold_d = '0' then\n"),
        "mulhsu takes b with its sign": ("rv_muldiv", "(b(31) and not f3(1)) & b", "b(31) & b"),
        "a negative number / 0 gives 1": ("rv_muldiv", "(a(31) xor b(31)) and (or b);", "(a(31) xor b(31));"),
        "remainder with the sign of the quotient": ("rv_muldiv", "neg_r  <= not f3(0) and a(31);", "neg_r  <= not f3(0) and (a(31) xor b(31));"),
        "nobody waits for the divider": ("rv_core", "hold_e   <= live_e and c_e.muldiv and not md_done;", "hold_e   <= live_e and c_e.muldiv and not md_done and not f3(2);"),
    },
    "trap": {
        "an interrupt saves the next address": ("rv_core", "        pc_m     <= pc_e;", "        pc_m     <= pc4_e when take_irq = '1' else pc_e;"),
        "the interrupted instruction finishes": ("rv_core", "valid_m <= live_e and not hold_e and not trap;", "valid_m <= live_e and not hold_e and not exc;"),
        "the interrupted store is sent": ("rv_core", "             and not mis and not take_irq and not c_e.illegal;", "             and not mis and not c_e.illegal;"),
        "the interrupted CSR instruction writes": ("rv_core", "                  and not take_irq and go;", "                  and go;"),
        "an interrupt breaks off a division": ("rv_core", "take_irq <= live_e and irq_req and not c_e.muldiv when", "take_irq <= live_e and irq_req when"),
        "mret leaves interrupts off": ("rv_csr", "        mie_bit <= mpie;\n", ""),
        "a trap leaves interrupts on": ("rv_csr", "        mpie    <= mie_bit;\n        mie_bit <= '0';", "        mpie    <= mie_bit;"),
        "timer before external": ("rv_csr", """  irq_cause <= "11011" when (irq(2) and en_ext) = '1' else""", """  irq_cause <= "10111" when (irq(1) and en_tim) = '1' else\n               "11011" when (irq(2) and en_ext) = '1' else"""),
        "a trap behind a jump counts": ("rv_core", "  trap     <= live_e and (exc or take_irq);", "  trap     <= valid_e and (exc or take_irq);"),
        "a misaligned store is sent": ("rv_core", "             and not mis and not take_irq and not c_e.illegal;", "             and not take_irq and not c_e.illegal;"),
    },
    "wait": {
        "nobody waits for the data": ("rv_core", "  go <= d_ready or not mem_m;", "  go <= '1';"),
        "decode does not wait for its word": ("rv_core", "valid_e <= valid_d and i_ready and not hazard", "valid_e <= valid_d and not hazard"),
        "a jump waits for the memory": ("rv_core", "        if jump_m = '1' then ", "        if jump_m = '1' and i_ready = '1' then "),
        "a CSR is written more than once": ("rv_core", "                  and not take_irq and go;", "                  and not take_irq;"),
        "mret is executed more than once": ("rv_core", "trap_m and go, mret and go, pc_m,", "trap_m and go, mret, pc_m,"),
        "waiting instructions are counted": ("rv_core", "tval_m, retire and go, irq,", "tval_m, retire, irq,"),
    },
    "rare": {
        "beq compares 31 bits": ("rv_pkg", "r := a ?= b; ", "r := a(30 downto 0) ?= b(30 downto 0);"),
        "pc + 4 has a carry only up to bit 15": ("rv_core", "std_logic_vector(unsigned(pc_f) + 4);", "pc_f(31 downto 16) & std_logic_vector(unsigned(pc_f(15 downto 0)) + 4);"),
    },
    "cache": {
        "the tag is one bit too short": ("rv_flash", "(tags(l) ?= i_addr(tag_t'range));", "(tags(l)(23 downto HI + 2) ?= i_addr(23 downto HI + 2));"),
        "the line is ready after its first word": ("rv_flash", "        if k = 2 ** WW - 1 then", "        if k = 0 then"),
        "the word is not read again": ("rv_flash", "      if i_en = '1' or again = '1' then", "      if i_en = '1' then"),
        "a load takes a word of the cache line": ("rv_flash", "      if valid = '1' and filling = '1' then", "      if valid = '1' and d_wait = '0' then",
                                                  "      if valid = '1' and filling = '0' then", "      if valid = '1' and d_wait = '1' then"),
        "a jump changes the line that is loaded": ("rv_flash", "    want(23 downto LO) & (LO - 1 downto 0 => '0');", "    i_addr(23 downto LO) & (LO - 1 downto 0 => '0');"),
    },
    "own": {
        "the wait for a load forgets rs2": ("rv_corex", "((uses_rs2(insn) or own_d = '1')", "(uses_rs2(insn)"),
        "the operands are copied one cycle later": ("rv_dot", "      if start = '1' then                      -- cycle 1: copy them", "      if busy = '1' then",
                                                    "      if busy = '1' then                       -- cycle 2: multiply", "      if busy2 = '1' then",
                                                    "      done <= busy or (done and not take);", "      busy2 <= busy;\n      done <= busy2 or (done and not take);",
                                                    "  signal busy : std_logic  := '0';", "  signal busy, busy2 : std_logic  := '0';"),
        "the sum of two products has 16 bits": ("rv_dot", "(resize(p(0), 18) + p(1)) + (resize(p(2), 18) + p(3))", "resize(p(0) + p(1), 18) + resize(p(2) + p(3), 18)"),
        "the result does not wait until it is taken": ("rv_dot", "done <= busy or (done and not take);", "done <= busy;"),
        "the divider starts too": ("rv_corex", "md_start    <= unit_start and not own_e;", "md_start    <= unit_start;"),
    },
    "soc": {
        "a request counts while the bus is busy": ("rv_soc", "  request   <= d_valid and d_ready;", "  request   <= d_valid;"),
        "the answer is chosen by the next address": ("rv_soc", "  with addr_r(31 downto 28) select d_rdata <=", "  with d_addr(31 downto 28) select d_rdata <="),
        "a write stays until the next request": ("rv_soc", "      late <= request;", "      late <= request or late;"),
        "one byte writes a whole register": ("rv_soc", "all_bytes <= and d_strb;", "all_bytes <= or d_strb;"),
        "all sent: only the transmitter is asked": ("rv_uart", "  idle <= tx_ready when waiting = 0 else '0';", "  idle <= tx_ready and not tx_valid;"),
        "nobody looks if there was room for a byte": ("rv_uart", "      if rx_valid = '1' and rx_room = '0' then", "      if false then"),
        "only the lower half of the time is compared": ("rv_timer", "irq   <= mtime ?>= mtimecmp;", "irq   <= mtime(31 downto 0) ?>= mtimecmp(31 downto 0);"),
        "set replaces the other bits": ("rv_gpio", "q <= q or w; ", "q <= w; "),
    },
}
# ]mistakes
# which cores run which programs for a group of mistakes, and how the failures are counted: column: beginnings of names
U = dict(official=("ui", "um"), random=("rand-", "randm-"), own=("own",), far=("far",))
GROUPS = {
    "single": (["single"], U), "core": (["core"], U),
    "trap": (["core"], dict(official=("mi", "p-u"), traps=("randt-",), irqs=("randi-",))),
    "rare": (["core", "corew"], dict(official=("ui", "um", "mi", "p-u"), random=("rand-", "randm-", "randt-", "randi-"), others=("own", "far", "c-"))),
    "own": (["corex", "corexw"], dict(programs=("c-dot",), random=("randx-",))),
    "cache": (["socf-256"], dict(random=("randf-",), programs=("c-", "a-"))),
    "soc": (["soc"], dict(programs=("a-", "c-"))),                         # and the tests of the blocks alone, tools/sim.py 14
    "wait": (["core", "corew"], dict(official=("ui", "um", "mi"), random=("rand-", "randm-", "randt-", "randi-"), own=("own",), far=("far",))),
}


def wrong(text, name, places):
    for a, b in zip(places[::2], places[1::2]):
        if text.count(a) != 1:
            sys.exit(f"{name}: the place was found {text.count(a)} times")
        text = text.replace(a, b)
    return text


def main():
    path = os.path.join(BOOK, "results", "mutants.json")
    done = json.load(open(path)) if os.path.exists(path) else {}
    pick = [x for x in sys.argv[1:] if x not in MISTAKES]                      # words of a name
    for group in [x for x in sys.argv[1:] if x in MISTAKES] or MISTAKES:
        cores, columns = GROUPS[group]
        for n, (name, (file, *places)) in enumerate(MISTAKES[group].items()):
            if pick and not any(x in name for x in pick):
                continue
            src = wrong(open(os.path.join(BOOK, "rtl", file + ".vhd"), encoding="utf-8").read(), name, places)
            d = f"/tmp/mutant-{group}"
            shutil.rmtree(d, ignore_errors=True)
            for x in ("rtl", "tests", "tools", "sw"):
                shutil.copytree(os.path.join(BOOK, x), os.path.join(d, x))
            os.makedirs(os.path.join(d, "results"))
            open(os.path.join(d, "rtl", file + ".vhd"), "w", encoding="utf-8").write(src)
            p = subprocess.run([sys.executable, "tools/run.py", "-c", ",".join(cores), *(x for c in columns.values() for x in c)], cwd=d,
                               env={**os.environ, "RV_WORK": f"/tmp/mutant-{group}-work"}, capture_output=True, text=True)
            if not re.search(r"^\d+ runs, ", p.stdout, re.M):
                sys.exit(f"{name}: run.py has ended early: {p.stdout[-300:]} {p.stderr[-600:]}")
            bad = [x.split()[1].rstrip(":").split("/") for x in p.stdout.split("\n") if x.startswith("FAIL")]
            r = {"name": name}
            if group == "rare":
                r["runs"] = int(re.search(r"^(\d+) runs, ", p.stdout, re.M)[1])
            for core in cores:
                for col, starts in columns.items():
                    r[col if len(cores) == 1 else f"{core}.{col}"] = sum(c == core and x.startswith(starts) for c, x in bad)
            if group == "soc":
                p = subprocess.run([sys.executable, "tools/sim.py", "14"], cwd=d, capture_output=True, text=True)
                r["alone"] = [x.split()[1].rstrip(":")[3:] for x in p.stdout.split("\n") if x.startswith("FAIL")]
            done[f"{group}-{n + 1}"] = r
            print(f"{group}: {r}", "" if bad else p.stdout.strip().split("\n")[-1], flush=True)
            with open(path + ".new", "w") as f:                          # never half a file
                json.dump(done, f, indent=0, sort_keys=True)
            os.replace(path + ".new", path)


if __name__ == "__main__":
    main()
