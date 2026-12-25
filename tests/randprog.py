"""randprog.py - random programs: few registers, many dependencies, loads, stores, branches and small loops."""
import random


def enc_r(f7, b, a, f3, d, op=0x33):
    return f7 << 25 | b << 20 | a << 15 | f3 << 12 | d << 7 | op


def enc_i(imm, a, f3, d, op=0x13):
    return (imm & 0xFFF) << 20 | a << 15 | f3 << 12 | d << 7 | op


def enc_s(imm, b, a, f3):
    return (imm >> 5 & 127) << 25 | b << 20 | a << 15 | f3 << 12 | (imm & 31) << 7 | 0x23


def enc_b(off, b, a, f3):
    return (off >> 12 & 1) << 31 | (off >> 5 & 63) << 25 | b << 20 | a << 15 | f3 << 12 | (off >> 1 & 15) << 8 | (off >> 11 & 1) << 7 | 0x63


def enc_u(imm, d, op):
    return (imm & 0xFFFFF) << 12 | d << 7 | op


def enc_j(off, d):
    return (off >> 20 & 1) << 31 | (off >> 1 & 1023) << 21 | (off >> 11 & 1) << 20 | (off >> 12 & 255) << 12 | d << 7 | 0x6F


BASE, COUNT = 30, 31                    # x30 points to the data, x31 counts loops


def illegal(r):
    """A word that no RV32IM processor may accept."""
    w = r.getrandbits(32)
    f3 = lambda k: w & ~0x707F | k << 12
    return r.choice([
        w & ~0x7F | r.choice([0x0B, 0x2B, 0x5B, 0x7B, 0x07, 0x27, 0x2F, 0x43, 0x00, 0x7F]),
        f3(r.choice([2, 3])) | 0x63, f3(r.choice([3, 6, 7])) | 0x03, f3(r.choice([3, 4, 5, 6, 7])) | 0x23,
        f3(r.randrange(1, 8)) | 0x67, f3(r.choice([1, 5])) | 0x13 | 0x04000000, f3(r.randrange(8)) | 0x33 | 0x04000000,
        f3(4) | 0x73])


def trouble(r, a, b, d, irqs=False):
    """An instruction that raises an exception, or one for the control registers."""
    return r.choice([
        illegal(r),
        enc_i(r.randrange(64), BASE, r.choice([1, 2, 5]), d, 0x03),
        enc_s(r.randrange(64), b, BASE, r.choice([1, 2, 3, 6])),
        enc_i(r.choice([0x340, 0x342, 0x343, 0x300, 0x7C0, 0xF14] + [0x300, 0x304, 0x340, 0xB02] * irqs), a, r.choice([1, 2, 3, 5, 6, 7]) if a else 2, d, 0x73),
        0x73, 0x100073])                                   # ecall, ebreak


# mtvec points to the handler at 0x10: it skips the instruction and counts in x29
HANDLER = [enc_i(16, 0, 0, 27), enc_i(0x305, 27, 1, 0, 0x73), enc_j(28, 0), enc_i(0, 0, 0, 0),
           enc_i(0x341, 0, 2, 27, 0x73), enc_i(4, 27, 0, 27), enc_i(0x341, 27, 1, 0, 0x73), enc_i(1, 29, 0, 29), 0x30200073]

# The same with interrupts. The handler at 0x20 answers the test bench (a store to 0x40000008) and divides, so
# that a division that was interrupted and not cleaned up would be noticed.
HANDLER_IRQ = [enc_i(32, 0, 0, 27), enc_i(0x305, 27, 1, 0, 0x73), enc_i(-1, 0, 0, 27), enc_i(0x304, 27, 1, 0, 0x73),
               enc_i(0x300, 8, 6, 0, 0x73), enc_j(4 * 15, 0), enc_i(0, 0, 0, 0), enc_i(0, 0, 0, 0),
               enc_i(0x342, 0, 2, 27, 0x73), enc_b(4 * 6, 0, 27, 4),                              # interrupt: below
               enc_i(0x341, 0, 2, 27, 0x73), enc_i(4, 27, 0, 27), enc_i(0x341, 27, 1, 0, 0x73), enc_i(0, BASE, 2, 27, 0x03), 0x30200073,
               enc_u(0x40000, 28, 0x37), enc_s(8, 27, 28, 2), enc_r(1, 29, 27, 4, 28), enc_i(1, 29, 0, 29), 0x30200073]


# [generate
STARTS = [0, 1, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF]
GOODBYE = [enc_i(1, 0, 0, 1), enc_u(0x40000, 2, 0x37),       # "passed"
           enc_s(0, 1, 2, 2), enc_j(0, 0)]


def program(seed, m=False, traps=False, irqs=False, length=400):
    r = random.Random(seed)
    regs = r.sample(range(1, 27), 6) + [0]
    code = HANDLER_IRQ[:] if irqs else HANDLER[:] if traps else []
    code += [enc_u(0x10, BASE, 0x37)]                  # data at 0x10000
    for d in regs[:-1]:                                # start values
        v = r.choice(STARTS + [r.getrandbits(32), r.getrandbits(32)])
        code += [enc_u((v + 0x800) >> 12, d, 0x37), enc_i(v, d, 0, d)]
    land = 0                               # the farthest target of a jump
    while len(code) < length:
        k, d, a, b = r.random(), *(r.choice(regs) for _ in range(3))
        f3, n, here = r.randrange(8), r.randrange(1, 6), len(code)
        if traps and r.random() < 0.15:
            code.append(trouble(r, a, b, d, irqs))
        elif k < 0.30:                                 # add, sub, sll ...
            f7 = r.choice([0, 0x20]) if f3 in (0, 5) else 0
            code.append(enc_r(f7, b, a, f3, d))
        elif k < 0.50:                                 # addi, slti ...
            imm = r.getrandbits(12)
            if f3 in (1, 5):
                imm = imm & 31 | (r.choice([0, 0x400]) if f3 == 5 else 0)
            code.append(enc_i(imm, a, f3, d))
        elif k < 0.55:
            op = r.choice([0x37, 0x17])
            code.append(enc_u(r.getrandbits(20), d, op))
        elif k < 0.70:
            f3 = r.choice([0, 1, 2, 4, 5])
            at = r.randrange(64) & -(1 << (f3 & 3))    # aligned
            code.append(enc_i(at, BASE, f3, d, 0x03))
        elif k < 0.80:
            f3 = r.randrange(3)
            at = r.randrange(64) & -(1 << f3)
            code.append(enc_s(at, b, BASE, f3))
        elif k < 0.90:
            land = max(land, here + n)
            code.append(enc_b(4 * n, b, a, r.choice([0, 1, 4, 5, 6, 7])))
        elif k < 0.91 and here >= land:      # jalr, also to odd addresses
            t, land = r.choice(regs[:-1]), here + n + 1
            to = 4 * n + 4 + r.randrange(2)
            code += [enc_u(0, t, 0x17), enc_i(to, t, 0, d, 0x67)]
        elif k < 0.93:
            land = max(land, here + n)
            code.append(enc_j(4 * n, d))
        elif k < 0.95 and here >= land:      # a loop nobody jumps into
            code += [enc_i(n, 0, 0, COUNT), enc_r(0, b, a, 0, d),
                     enc_i(-1, COUNT, 0, COUNT), enc_b(-8, 0, COUNT, 1)]
        elif m:
            code.append(enc_r(1, b, a, f3, d))
    return code + [enc_i(0, 0, 0, 0)] * 8 + GOODBYE    # jumps land here
# ]generate


# [far
def far(seed, hops=200, size=1 << 15):
    """A chain of jumps over every distance, each to the next one."""
    r = random.Random(seed)
    code, at, end = {}, 0, size - 8            # word address: instruction
    for _ in range(hops):
        jal, to = r.random() < 0.4, at
        while to in code or to == at or not 0 <= to < end:
            bits = r.randrange(1, 15 if jal else 10)
            d = 1 << bits | r.choice([0, r.getrandbits(bits)])
            to = at + r.choice([d, -d])
        code[at] = (enc_j(4 * (to - at), 5) if jal else
                    enc_b(4 * (to - at), 0, 0, 0))     # beq x0, x0
        at = to
    code[at] = enc_u(end * 4 + 0x800 >> 12, 6, 0x37)   # jalr to the end
    code[at + 1] = enc_i(end * 4, 6, 0, 0, 0x67)
    code.update({end + k: w for k, w in enumerate(GOODBYE)})
    return [code.get(k, 0) for k in range(size)]
# ]far
