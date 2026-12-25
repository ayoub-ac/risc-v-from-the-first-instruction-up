"""same_bits.py - do two bitstreams configure the device in the same way? Everything except the header must be equal."""
import struct
import sys


def body(path):
    data = open(path, "rb").read()
    at = data.index(bytes.fromhex("AA995566"))
    return data[at:]


a, b = body(sys.argv[1]), body(sys.argv[2])
if a == b:
    print(f"equal: {len(a):,} bytes")
else:
    n = sum(x != y for x, y in zip(a, b))
    print(f"DIFFERENT: {len(a):,} and {len(b):,} bytes, {n:,} differ, first at {next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), None)}")
    sys.exit(1)
