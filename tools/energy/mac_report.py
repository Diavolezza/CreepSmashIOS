"""Median and spread per scene of the raw values of tools/energy/mac.sh, old against new.

Spread: half the distance between the quartiles, in percent of the median. "p": chance to see a difference in
the medians at least this large if both versions were the same (permutation test, 10,000 shuffles)."""
import csv, random, statistics as st, sys

rows = list(csv.DictReader(open(sys.argv[1])))
MEASURES = [("instructions", 1e9, "G instr."), ("cycles", 1e9, "G cycles"), ("cpu_s", 1, "CPU s"), ("joules", 1, "J")]
FIRST = list(rows[0]).index("joules") + 1
COUNTERS = list(rows[0])[FIRST:]

def spread(values):
    q = st.quantiles(values, n=4, method="inclusive")
    return (q[2] - q[0]) / 2 / st.median(values) * 100 if st.median(values) else 0

def chance(a, b):
    seen = abs(st.median(a) - st.median(b)); both = a + b; rng = random.Random(1); hits = 0
    for _ in range(10_000):
        rng.shuffle(both)
        hits += abs(st.median(both[:len(a)]) - st.median(both[len(a):])) >= seen
    return hits / 10_000

print("| Scene | | Old | ± | New | ± | Change | p |\n|---|---|---:|---:|---:|---:|---:|---:|")
for scene in dict.fromkeys(r["scene"] for r in rows):
    def values(version, key): return [float(r[key]) for r in rows if r["scene"] == scene and r["version"] == version]
    for key, unit, name in MEASURES:
        a, b = ([v / unit for v in values(version, key)] for version in ("old", "new"))
        if len(a) < 2 or not st.median(a): continue
        change = (st.median(b) / st.median(a) - 1) * 100
        print(f"| {scene} | {name} | {st.median(a):.3f} | {spread(a):.1f} % | {st.median(b):.3f} | {spread(b):.1f} % | {change:+.1f} % | {chance(a, b):.3f} |")
    for key in ["ticks"] + COUNTERS:
        a, b = values("old", key), values("new", key)
        if st.median(a) or st.median(b):
            print(f"| {scene} | {key} (count) | {st.median(a):.0f} | {min(a):.0f}–{max(a):.0f} | {st.median(b):.0f} | {min(b):.0f}–{max(b):.0f} | | |")
