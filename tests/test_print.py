"""test_print.py - the small printf of sw/print.c against the one of the C library of the PC: python3 tests/test_print.py

Results: results/facts/15-print.cases.json.
"""
import ctypes
import json
import os
import random
import subprocess
import tempfile

BOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CASES = 100_000


def main():
    d = tempfile.mkdtemp()
    with open(os.path.join(d, "put.c"), "w") as f:
        f.write("char text[4096]; int n; void uart_put(char c) { text[n++] = c; text[n] = 0; }\n")
    subprocess.run(["cc", "-shared", "-fPIC", "-Wall", "-Wextra", "-Werror", "-o", f"{d}/print.so", f"{BOOK}/sw/print.c", f"{d}/put.c"], check=True)
    own, libc = ctypes.CDLL(f"{d}/print.so"), ctypes.CDLL(None)
    text, n = (ctypes.c_char * 4096).in_dll(own, "text"), ctypes.c_int.in_dll(own, "n")
    r = random.Random(1)
    for k in range(CASES):
        form, args = "", []
        for _ in range(r.randrange(1, 5)):
            form += r.choice(["", "x", " = ", "100%%", "\n"])
            kind = r.choice("dduuxxsc")
            width = r.choice(["", "", str(r.randrange(1, 14))])
            fill = r.choice(["", "0"]) if width and kind in "dux" else ""
            form += "%" + fill + (width if kind in "dux" else "") + kind
            if kind == "s":
                args.append(r.choice([b"", b"a", b"some words"]))
            elif kind == "c":
                args.append(ctypes.c_int(r.randrange(32, 127)))
            else:
                v = r.choice([0, 1, 9, 10, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, r.getrandbits(32), r.getrandbits(r.randrange(1, 32))])
                args.append(ctypes.c_uint32(v))
        n.value = 0
        text[0] = b"\0"
        own.print(form.encode(), *args)
        want = ctypes.create_string_buffer(4096)
        libc.snprintf(want, 4096, form.encode(), *args)
        assert text.value == want.value, f"case {k}: {form!r} {args}: {text.value!r}, not {want.value!r}"
    print(f"{CASES} texts, all equal")
    os.makedirs(f"{BOOK}/results/facts", exist_ok=True)
    with open(f"{BOOK}/results/facts/15-print.cases.json", "w") as f:
        json.dump(CASES, f)


main()
