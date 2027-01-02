#!/usr/bin/env python3
"""Compares walk-throughs measured by the app. usage: smoothness_report.py <label>=<file>[,<file>...] ..."""
import json, statistics, sys
runs = {}
for a in sys.argv[1:]:
    k, fs = a.split("=", 1); runs[k] = [json.load(open(f)) for f in fs.split(",")]
def group(n):
    w = n.split()
    return n if w[0] in ("scroll", "open", "close", "player", "settle") else " ".join(w[:1] + ([w[2]] if w[0] == "page" else []))
first = max((r for v in runs.values() for r in v), key=lambda r: len(r["phases"]))
print(f"{first['device']}, {first['system']}, {first['hertz']} Hz, {first['songs']} songs")
# A group is an average, so it may only hold steps that every build has.
shared = set.intersection(*({p["name"] for r in v for p in r["phases"]} for v in runs.values()))
names = []
for p in first["phases"]:
    for g in (group(p["name"]), p["name"]):
        if g not in names and (g == group(p["name"]) or p["name"].split()[0] in ("switch", "idle")): names.append(g)
def stat(rs, n, key):
    out = []
    for r in rs:
        ps = [p for p in r["phases"] if p["name"] == n] or [p for p in r["phases"] if group(p["name"]) == n and p["name"] in shared]
        if not ps: continue
        if key == "worst": out.append(statistics.median(p["worst"] for p in ps))
        elif key == "each": out.append(sum(p["main"] for p in ps) / max(1, sum(p["frames"] for p in ps)))
        elif key == "fps": out.append(sum(p["frames"] for p in ps) / sum(p["seconds"] for p in ps))
        else: out.append(sum(p[key] for p in ps) / len(ps))
    return statistics.median(out) if out else float("nan")
print("per step: main-thread ms | whole app ms | main-thread ms per frame | frames/s | typical longest gap ms")
for n in names:
    print(f"{n:30}" + "   ".join(f"{k}: " + " ".join(f"{stat(r, n, x):6.{1 if x == 'each' else 0}f}" for x in ("main", "process", "each", "fps", "worst")) for k, r in runs.items()))
for k, r in runs.items(): print(k, "memory MB (start, after one round of worlds, after two, highest):", [x["memory"] for x in r])
