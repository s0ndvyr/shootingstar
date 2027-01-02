#!/usr/bin/env python3
"""Checks an iPhone binary for what a simulator cannot show.

usage: check_binary.py <binary> <largest stack frame allowed, in bytes>

1. Stack. The main thread has 1 MB on an iPhone and 8 MB in a simulator. Interface code is called dozens of levels deep, so a
   function that reserves tens of kilobytes works in a simulator and ends the app on a phone. Large values stored directly in
   views are the usual reason.
2. Libraries. Everything the app cannot start without has to be part of iOS, because nothing is embedded.
"""
import re, subprocess, sys

binary, limit = sys.argv[1], int(sys.argv[2])
run = lambda *a: subprocess.run(a, capture_output=True, text=True, check=True).stdout
objdump = ["xcrun", "llvm-objdump"] if sys.platform == "darwin" else ["llvm-objdump"]
failed = False

frames, name = {}, None
for line in run(*objdump, "-d", "--no-show-raw-insn", binary).splitlines():
    if line.endswith(">:"):
        name = line.split("<", 1)[1][:-2]; frames.setdefault(name, 0); continue
    m = re.search(r"\tsub\tsp, sp, #(0x[0-9a-f]+|\d+)(, lsl #12)?", line)
    if m: frames[name] += int(m[1], 0) * (4096 if m[2] else 1); continue
    m = re.search(r"\tstp\t.*\[sp, #-(0x[0-9a-f]+|\d+)\]!", line)
    if m: frames[name] += int(m[1], 0)
if len(frames) < 1000: sys.exit("The binary could not be read")
worst = sorted(frames.items(), key=lambda f: -f[1])
print(f"Stack frames in {len(frames)} functions: largest {worst[0][1]} bytes, {sum(v >= 16384 for v in frames.values())} of 16 KB or more, {sum(v >= 4096 for v in frames.values())} of 4 KB or more")
names = subprocess.run((["xcrun"] if sys.platform == "darwin" else []) + ["swift-demangle", "--simplified"], input="\n".join(n for n, _ in worst[:25]), capture_output=True, text=True).stdout.splitlines()
for (_, v), n in zip(worst[:25], names): print(f"{v:8} {n[:200]}")
if worst[0][1] > limit: failed = True; print(f"error: a function needs {worst[0][1]} bytes of stack; the limit is {limit}")

for m in re.finditer(r"cmd LC_LOAD_(WEAK_)?DYLIB\n.*\n\s+name (\S+)", run(*objdump, "--macho", "--private-headers", binary)):
    if not m[1] and not m[2].startswith(("/System/Library/Frameworks/", "/usr/lib/")): failed = True; print(f"error: {m[2]} would have to be embedded")
    if "SwiftUICore" in m[2]: failed = True; print("error: SwiftUICore does not exist before iOS 18")
sys.exit(failed)
