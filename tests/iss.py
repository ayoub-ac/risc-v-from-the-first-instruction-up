"""iss.py - RV32IM with machine mode in Python: the reference for every core of the book."""
M32 = 0xFFFF_FFFF


def sx(v, bits):
    """Sign extension."""
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


class Trap(Exception):
    def __init__(self, cause, value=0):
        self.cause, self.value = cause, value


class Iss:
    # [state
    def __init__(self, image, size=1 << 17, m_ext=True, zicsr=True,
                 soc=False):
        self.mem = bytearray(image) + bytes(size - len(image))
        self.x, self.pc = [0] * 32, 0
        self.m_ext, self.zicsr = m_ext, zicsr
        self.csr = {0x300: 0x1800, 0x304: 0, 0x305: 0, 0x340: 0,
                    0x341: 0, 0x342: 0, 0x343: 0, 0x344: 0}
        self.count, self.exit, self.out = 0, None, ""
        self.offset = 0                           # minstret - count
        self.soc = soc                            # with peripherals
    # ]state

    # [memory
    def read(self, a, n):
        if a % n:
            raise Trap(4, a)
        if a >> 28 == 4:
            return 0
        if a >> 28 and self.soc:                  # only the hardware knows
            return self.seen
        a &= len(self.mem) - 1
        return int.from_bytes(self.mem[a:a + n], "little")

    def write(self, a, v, n):
        if a % n:
            raise Trap(6, a)
        if a >> 28 == 4:                          # the outside world
            if a & 15 == 0:
                self.exit = v & M32
            elif a & 15 == 4:
                self.out += chr(v & 255)
        elif not (a >> 28 and self.soc):
            a &= len(self.mem) - 1
            self.mem[a:a + n] = (v & ((1 << 8 * n) - 1)).to_bytes(n, "little")
    # ]memory

    # [step
    def step(self, seen=0):
        """One instruction: (pc, insn, rd, value, store, trap), rd = 0: none.
        seen is what the core wrote. Only the counters need it."""
        self.seen = seen
        pc, x = self.pc, self.x
        i = int.from_bytes(self.mem[pc:pc + 4], "little")
        op, rd, f3 = i & 127, i >> 7 & 31, i >> 12 & 7
        a, b, f7 = x[i >> 15 & 31], x[i >> 20 & 31], i >> 25
        imm_i = sx(i >> 20, 12)
        nxt, v, store, trap = (pc + 4) & M32, None, None, False
        try:
            if op == 0x37:                                       # lui
                v = i & 0xFFFFF000
            elif op == 0x17:                                     # auipc
                v = pc + (i & 0xFFFFF000)
            elif op == 0x6F:                                     # jal
                v, nxt = nxt, pc + sx((i >> 31) << 20 | (i >> 12 & 255) << 12
                                      | (i >> 20 & 1) << 11
                                      | (i >> 21 & 1023) << 1, 21)
            elif op == 0x67 and f3 == 0:                         # jalr
                v, nxt = nxt, (a + imm_i) & ~1
            elif op == 0x63 and f3 not in (2, 3):                # branches
                lt = sx(a, 32) < sx(b, 32) if f3 < 6 else a < b
                if (lt if f3 & 4 else a == b) != bool(f3 & 1):
                    nxt = pc + sx((i >> 31) << 12 | (i >> 7 & 1) << 11
                                  | (i >> 25 & 63) << 5
                                  | (i >> 8 & 15) << 1, 13)
            elif op == 0x03 and f3 in (0, 1, 2, 4, 5):           # loads
                n = 1 << (f3 & 3)
                v = self.read((a + imm_i) & M32, n)
                v = v if f3 & 4 else sx(v, 8 * n)
            elif op == 0x23 and f3 < 3:                          # stores
                at = (a + sx(f7 << 5 | rd, 12)) & M32
                self.write(at, b, 1 << f3)
                store = (at, b & ((1 << (8 << f3)) - 1), 1 << f3)
            elif op in (0x13, 0x33):
                v = self.arith(op, f3, f7, a, b, imm_i, i)
            elif op == 0x0F:                                     # fence
                pass
            elif op == 0x73 and self.zicsr:
                v, nxt = self.system(i, f3, a, nxt)
            else:
                raise Trap(2, i)
            if nxt & 3:
                raise Trap(0, nxt & M32)
        except Trap as t:
            v, store, trap = None, None, True
            nxt = self.enter(pc, t)
        self.pc = nxt & M32
        if v is not None and rd:
            x[rd] = v & M32
        self.count += 1
        return pc, i, rd if v is not None else 0, (v or 0) & M32, store, trap
    # ]step

    # [arith
    def arith(self, op, f3, f7, a, b, imm, i):
        sub = f7 == 0x20
        if op == 0x33 and f7 == 1 and self.m_ext:
            return self.muldiv(f3, a, b)
        if op == 0x13:
            b = imm & M32
            sub = sub and f3 == 5
        if (op == 0x33 or f3 in (1, 5)) and f7 not in (0, 0x20) \
                or f7 == 0x20 and (op == 0x33 and f3 not in (0, 5) or f3 == 1):
            raise Trap(2, i)
        return (a - b if sub else a + b, a << (b & 31),
                sx(a, 32) < sx(b, 32), a < b, a ^ b,
                (sx(a, 32) if sub else a) >> (b & 31), a | b, a & b)[f3]

    def muldiv(self, f3, a, b):
        sa, sb = sx(a, 32), sx(b, 32)
        if f3 < 4:
            return (sa * sb, sa * sb >> 32, sa * b >> 32, a * b >> 32)[f3]
        if f3 & 1:
            sa, sb = a, b
        if sb == 0:
            return M32 if f3 < 6 else a
        q = abs(sa) // abs(sb) * (1 if (sa < 0) == (sb < 0) else -1)
        return q if f3 < 6 else sa - q * sb
    # ]arith

    # [system
    def system(self, i, f3, a, nxt):
        c, n = self.csr, i >> 20
        if f3 == 0:
            if i == 0x73:
                raise Trap(11)                                   # ecall
            if i == 0x100073:
                raise Trap(3, 0)                                 # ebreak
            if i == 0x30200073:                                  # mret
                s = c[0x300]
                c[0x300] = s & ~0x88 | (s >> 4 & 8) | 0x80 | 0x1800
                return None, c[0x341]
            if i == 0x10500073:                                  # wfi
                return None, nxt
            raise Trap(2, i)
        done = self.count + self.offset & (1 << 64) - 1
        known = {**c, **{k: self.seen for k in (0xB00, 0xB80, 0xC00, 0xC80)},
                 0xB02: done & M32, 0xC02: done & M32, 0xB82: done >> 32, 0xC82: done >> 32,
                 0xF11: 0, 0xF12: 0, 0xF13: 0, 0xF14: 0, 0x301: 0x40000100 | self.m_ext << 12}
        write = f3 in (1, 5) or i >> 15 & 31
        if f3 == 4 or n not in known or n >> 10 == 3 and write:
            raise Trap(2, i)
        old = known[n]
        s = i >> 15 & 31 if f3 & 4 else a
        new = (s, old | s, old & ~s)[(f3 & 3) - 1]
        if write and n in (0xB02, 0xB82):         # the instruction itself is not counted
            low, high = (new, done >> 32) if n == 0xB02 else (done & M32, new)
            self.offset = (high << 32 | low & M32) - self.count - 1
        if write and n in c:
            keep = {0x300: 0x88, 0x304: 0x888, 0x305: ~3, 0x341: ~3,
                    0x344: 0}.get(n, M32)
            c[n] = new & keep & M32 | (0x1800 if n == 0x300 else 0)
        return old, nxt

    def enter(self, pc, t):
        """A trap: remember where and why, switch interrupts off, jump."""
        c = self.csr
        if not self.zicsr:
            return pc + 4
        self.offset -= 1                          # it does not count as executed
        c[0x341], c[0x342], c[0x343] = pc, t.cause, t.value & M32
        c[0x300] = c[0x300] & ~0x88 | (c[0x300] & 8) << 4 | 0x1800
        return c[0x305]
    # ]system

    # [interrupt
    def enabled(self, cause):
        return self.csr[0x300] & 8 and self.csr[0x304] >> cause & 1

    def interrupt(self, cause):
        """The core has taken one before the next instruction."""
        self.pc = self.enter(self.pc, Trap(1 << 31 | cause))
        self.offset += 1                          # no instruction was lost
    # ]interrupt
