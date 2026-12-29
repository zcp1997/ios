#!/usr/bin/env python3
"""Turns what tools/ios16/reads.c wrote into places in the app's sources, the most frequent first.

    tools/ios16/reads.py <the app's library> <file>...
"""
import collections
import pathlib
import platform
import re
import subprocess
import sys

library, files = sys.argv[1], sys.argv[2:]
# Each stack as offsets in the library, which loads elsewhere at every launch.
stacks = collections.defaultdict(collections.Counter)
for file in files:
    for line in pathlib.Path(file).read_text(errors="replace").splitlines():
        if re.fullmatch(r"read( 0x[0-9a-f]+){2,}", line):
            base, *frames = (int(word, 16) for word in line.split()[1:])
            stacks[tuple(frame - base for frame in frames)][pathlib.Path(file).stem] += 1

offsets = sorted({offset for stack in stacks for offset in stack})
names = {}
for at in range(0, len(offsets), 1000):
    part = offsets[at:at + 1000]
    found = subprocess.run(
        ["atos", "-o", library, "-arch", platform.machine(), "-offset", *map(hex, part)],
        capture_output=True, text=True)
    if found.returncode:
        sys.exit(f"error: atos: {found.stderr.strip()}")
    names.update(zip(part, found.stdout.splitlines(), strict=True))

# The app's own lines, without the library's and those that macros and thunks have none of.
places = collections.defaultdict(collections.Counter)
placed = 0
for stack, screens in stacks.items():
    lines = []
    for offset in stack:
        name = names[offset]
        if re.search(r"\((\w|\+|-)+\.swift:[1-9]\d*\)$", name) and "Perception" not in name.rsplit("(", 1)[1]:
            if name not in lines:
                lines.append(name)
    placed += bool(lines)
    places[tuple(lines[:6]) or tuple(names[offset] for offset in stack[:12])].update(screens)
for lines, screens in sorted(places.items(), key=lambda place: -sum(place[1].values())):
    print(f"{sum(screens.values())} reads, {', '.join(screens)}")
    print("".join(f"    {re.sub(r' [(]in [^)]*[)]', '', line)}\n" for line in lines))
print(f"{sum(sum(screens.values()) for screens in stacks.values())} reads at {len(places)} places; {placed} of {len(stacks)} stacks have lines")
if stacks and not placed:
    sys.exit("error: no stack has a line of the sources")
