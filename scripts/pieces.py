"""The parts of a disk image that hold anything: pieces.py list|bytes IMAGE

list: one line for each part, where it begins and how long it is, in MiB. bytes: what the parts hold, one after another.
The first 256 MiB are always a part: the disk they go to does not hold zeros there."""
import sys

MIB, FIRST, MOST = 1 << 20, 256, 64

def pieces(path):
    zeros, start, at = bytes(MIB), None, 0
    with open(path, "rb") as image:
        while block := image.read(MIB):
            holds = at < FIRST or block != zeros[: len(block)]
            if start is not None and (not holds or at - start == MOST):
                yield start, at - start
                start = None
            if holds and start is None:
                start = at
            at += 1
    if start is not None:
        yield start, at - start

what, path = sys.argv[1:]
with open(path, "rb") as image:
    for start, count in pieces(path):
        if what == "list":
            print(start, count)
        else:
            image.seek(start * MIB)
            sys.stdout.buffer.write(image.read(count * MIB))
