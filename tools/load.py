"""load.py - sends a program to the boot loader of the book, and shows what it answers:

    python3 tools/load.py /dev/ttyUSB1 app.bin        (Windows: COM5)
"""
import sys
import zlib

BAUD = 1_000_000
ANSWERS = {b"K": "loaded", b"C": "wrong checksum", b"T": "bytes are missing", b"S": "wrong size"}


# [frame
def frame(program):
    """'L', length, program, CRC-32 of length and program."""
    program += bytes(-len(program) % 4)
    body = len(program).to_bytes(4, "little") + program
    return b"L" + body + zlib.crc32(body).to_bytes(4, "little")
# ]frame


# [load
def load(port, program, attempts=3):
    """Waits for the prompt and sends. Returns the last answer."""
    answer = b""
    for _ in range(attempts):
        while port.read(1) != b">":     # until somebody presses reset
            pass
        port.write(frame(program))
        while (answer := port.read(1)) not in ANSWERS:
            pass
        print(ANSWERS[answer])
        if answer in b"KS":             # another attempt is useless
            break
    return answer
# ]load


if __name__ == "__main__":
    import serial                              # package pyserial
    with serial.Serial(sys.argv[1], BAUD, timeout=1) as line:
        if load(line, open(sys.argv[2], "rb").read()) == b"K":
            while True:                        # the output of the program
                sys.stdout.buffer.write(line.read(1))
                sys.stdout.flush()
