#!/usr/bin/env python3
"""Compares walk-throughs measured by the app. usage: smoothness_report.py <label>=<file>[,<file>...] ..."""
import json, statistics, sys
runs = {}
for a in sys.argv[1:]:
    k, fs = a.split("=", 1); runs[k] = [json.load(open(f)) for f in fs.split(",")]
def group(n):
    w = n.split()
    return n if w[0] in ("scroll", "open", "close", "player") else " ".join(w[:1] + ([w[2]] if w[0] == "page" else []))
first = next(iter(runs.values()))[0]
print(f"{first['device']}, {first['system']}, {first['hertz']} Hz, {first['songs']} songs")
names = []
for p in first["phases"]:
    for g in (group(p["name"]), p["name"]):
        if g not in names and (g == group(p["name"]) or p["name"].split()[0] in ("switch", "idle")): names.append(g)
def stat(rs, n, key):
    out = []
    for r in rs:
        ps = [p for p in r["phases"] if p["name"] == n] or [p for p in r["phases"] if group(p["name"]) == n]
        if key == "worst": out.append(statistics.median(p["worst"] for p in ps))
        else: out.append(sum(p[key] for p in ps) / sum(p["seconds"] for p in ps))
    return statistics.median(out)
print("per second of each step: main-thread ms | whole app ms | ms of lateness | typical longest gap ms | frames")
for n in names:
    print(f"{n:32}" + "   ".join(f"{k}: " + " ".join(f"{stat(r, n, x):6.0f}" for x in ("main", "process", "late", "worst", "frames")) for k, r in runs.items()))
for k, r in runs.items(): print(k, "memory MB (start, after one round of worlds, after two):", [x["memory"] for x in r])
