#!/usr/bin/env python3
"""Before you blink: the study's analysis, from export to results. Python 3.9 or later, nothing to install.

    python3 analyse.py runs.csv       analyse an export of private.blink_study_data
    python3 analyse.py --check        make up players with known effects and confirm this script finds them

The rules are written down in METHOD.md. The same file in gives the same numbers out: the random seed is fixed.
"""
import csv, random, statistics as st, sys

SEED, DRAWS, SMALLEST, MISS = 20261225, 2000, 10, 1000
REACT, CHOICE, TIMED = ("toast", "mozzie", "light"), ("ducks", "cat", "durian"), ("kopi", "bus")
ORDER = {
    "age": ["Under 10", "10 to 12", "13 to 17", "18 to 24", "25 to 34", "35 to 44", "45 to 54", "55 to 64", "65 and over"],
    "gender": ["Female", "Male", "Another gender"],
    "work": ["Desk or computer", "On my feet or with my hands", "Driving or machinery", "Caring, teaching or serving", "Studying", "Retired or not working"],
    "active": ["Hardly at all", "Under 1 hour", "1 to 2.5 hours", "Over 2.5 hours"],
    "games": ["Hardly ever", "Some weeks", "Most weeks", "Most days"],
    "sleep": ["Under 5 hours", "5 to 6 hours", "7 to 8 hours", "9 hours or more"],
}

def hit(run, key):
    """A round's time in ms, or None when it was missed or not played."""
    v = run.get(key)
    return None if v in (None, "", "null") or int(float(v)) >= MISS else int(float(v))

def mean_of(run, keys):
    v = [hit(run, k) for k in keys]
    return st.mean(v) if None not in v else None

def interval(values, stat=st.median):
    rng = random.Random(SEED)
    d = sorted(stat(rng.choices(values, k=len(values))) for _ in range(DRAWS))
    return d[int(.025 * DRAWS)], d[int(.975 * DRAWS) - 1]

def show(label, values):
    values = [v for v in values if v is not None]
    if len(values) < SMALLEST:
        print(f"  {label:<44} held back, fewer than {SMALLEST} people")
        return None
    lo, hi = interval(values)
    print(f"  {label:<44} {st.median(values):7.0f} ms   95% interval {lo:.0f} to {hi:.0f}   n={len(values)}")
    return st.median(values), lo, hi

def difference(label, a, b):
    """Two separate groups: median of a minus median of b."""
    if min(len(a), len(b)) < SMALLEST:
        print(f"  {label:<44} held back, fewer than {SMALLEST} people in a group")
        return None
    rng = random.Random(SEED)
    d = sorted(st.median(rng.choices(a, k=len(a))) - st.median(rng.choices(b, k=len(b))) for _ in range(DRAWS))
    out = st.median(a) - st.median(b), d[int(.025 * DRAWS)], d[int(.975 * DRAWS) - 1]
    print(f"  {label:<44} {out[0]:+7.0f} ms   95% interval {out[1]:+.0f} to {out[2]:+.0f}   n={len(a)} and {len(b)}")
    return out

def ranks(v):
    s = sorted(range(len(v)), key=v.__getitem__); out = [0.0] * len(v); i = 0
    while i < len(s):
        j = i
        while j + 1 < len(s) and v[s[j + 1]] == v[s[i]]: j += 1
        for k in range(i, j + 1): out[s[k]] = (i + j) / 2
        i = j + 1
    return out

def together(label, pairs):
    """Spearman correlation: do two things rise together (+1), move apart (-1), or neither (0)?"""
    pairs = [p for p in pairs if None not in p]
    if len(pairs) < SMALLEST:
        print(f"  {label:<44} held back, fewer than {SMALLEST} people")
        return None
    def rho(p):
        x, y = ranks([a for a, _ in p]), ranks([b for _, b in p]); mx, my = st.mean(x), st.mean(y)
        d = (sum((a - mx) ** 2 for a in x) * sum((b - my) ** 2 for b in y)) ** .5
        return sum((a - mx) * (b - my) for a, b in zip(x, y)) / d if d else 0.0
    rng = random.Random(SEED)
    d = sorted(rho(rng.choices(pairs, k=len(pairs))) for _ in range(DRAWS))
    out = rho(pairs), d[int(.025 * DRAWS)], d[int(.975 * DRAWS) - 1]
    print(f"  {label:<44} {out[0]:+7.2f}      95% interval {out[1]:+.2f} to {out[2]:+.2f}   n={len(pairs)}")
    return out

def gap(runs, a, b):
    """The same player's two times, subtracted. The device's own delay cancels out."""
    return [x - y for x, y in ((mean_of(r, a), mean_of(r, b)) for r in runs) if x is not None and y is not None]

def analyse(rows):
    versions = sorted({r["version"] for r in rows if r.get("version")}, key=lambda v: [int(x) for x in v.split(".")])
    if not versions: sys.exit("No runs with a version number. Runs before version 1.0 are not used.")
    major = versions[-1].split(".")[0]
    kept = [r for r in rows if r.get("version", "").split(".")[0] == major]
    main = [r for r in kept if int(r["attempt"]) == 1 and r.get("played_before") == "No"]
    print(f"Runs in the file: {len(rows)}. Version {major}.x: {len(kept)}. First attempts by new players, used below: {len(main)}\n")
    R = {}
    print("What slows people down (same player, so the device cancels out)")
    R["search"] = show("Mozzie minus Toast", gap(main, ("mozzie",), ("toast",)))
    R["decoy"] = show("Green light minus Toast", gap(main, ("light",), ("toast",)))
    R["predict"] = show("Kopi error minus reaction time", gap(main, ("kopi",), REACT))
    R["timing"] = together("Kopi error with Bus error", [(hit(r, "kopi"), hit(r, "bus")) for r in main])
    print("\nWording and numbers (assigned at random)")
    say = lambda w: [hit(r, "cat") for r in main if r.get("cat_wording") == w and hit(r, "cat") is not None]
    R["not"] = difference('"Tap not the cat" minus "Tap the duck"', say("not"), say("do"))
    R["prices"] = together("Price gap with Durian time", [(int(r["price_gap"]) if r.get("price_gap") else None, hit(r, "durian")) for r in main])
    for how in ("touch", "mouse"):
        part = [r for r in main if r.get("input") == how]
        print(f"\nPeople, playing by {how}")
        for dim, order in ORDER.items():
            print(f" {dim}")
            for label in order:
                g = [r for r in part if r.get(dim) == label]
                if not g: continue
                R[how, dim, label] = show(f"{label}, reaction", [mean_of(r, REACT) for r in g])
                show(f"{label}, choice minus reaction", gap(g, CHOICE, REACT))
                if dim == "age" and len(g) >= SMALLEST:
                    b = [r for r in g if r.get("button") not in (None, "", "null")]
                    if b: print(f"  {label + ', touched the red button':<44} {100 * sum(hit(r, 'button') is None for r in b) / len(b):6.0f}%")
    print("\nPractice (same player, version kept the same)")
    who = {}
    for r in kept: who.setdefault(r["person"], {})[int(r["attempt"])] = float(r["total_ms"])
    for a, b in ((1, 2), (2, 3)):
        R["practice", a] = show(f"Total, run {a} minus run {b}", [p[a] - p[b] for p in who.values() if a in p and b in p])
    return R

def pretend(n=1200):
    """Made-up players with effects we chose, to test the script. Never mixed with real data."""
    g = random.Random(7); rows = []
    for p in range(n):
        age = g.choice(ORDER["age"]); how = g.choice(("touch", "touch", "mouse")); lag = g.gauss(90, 25) if how == "touch" else g.gauss(25, 6)
        base = 210 + (60 if age == "65 and over" else 0) + g.gauss(0, 20); word = g.choice(("not", "do")); skill = g.gauss(0, 20)
        for attempt in range(1, g.choice((1, 1, 3)) + 1):
            price = g.randint(1, 9); t = lambda x, s=25: max(100, round(base + lag + x + g.gauss(0, s) - 30 * (attempt > 1)))
            r = dict(toast=t(0), mozzie=t(60), light=t(30), button=1000 if g.random() < .2 else 0, kopi=abs(round(45 + skill + g.gauss(0, 12))), bus=abs(round(50 + skill + g.gauss(0, 12))),
                     ducks=t(500, 80), cat=t(380 if word == "not" else 300, 60), pop=min(999, t(600, 90)), durian=t(480 - 15 * price, 60))
            for k in REACT + CHOICE:
                if g.random() < .04: r[k] = MISS
            rows.append({**{k: str(min(MISS, v)) for k, v in r.items()}, "person": str(p), "version": "1.0", "attempt": str(attempt), "played_before": "Yes" if p % 10 == 0 else "No",
                         "age": age, "gender": "", "work": "", "active": "", "games": "", "sleep": "", "input": how, "cat_wording": word, "price_gap": str(price), "total_ms": str(sum(r.values()))})
    return rows

def check():
    R = analyse(pretend())
    near = lambda x, want, by: abs(x[0] - want) <= by and x[1] - by <= want <= x[2] + by
    tests = {"mozzie is 60 slower": near(R["search"], 60, 8), "green light is 30 slower": near(R["decoy"], 30, 8), '"not" costs 80': near(R["not"], 80, 20),
             "wider price gaps are quicker": R["prices"][2] < 0, "kopi and bus go together": R["timing"][1] > 0, "prediction beats reaction": R["predict"][2] < 0,
             "the oldest group is 60 slower": near((R["touch", "age", "65 and over"][0] - R["touch", "age", "35 to 44"][0], -1e9, 1e9), 60, 20),
             "practice shows on run 2": R["practice", 1][1] > 0, "and not again on run 3": R["practice", 2][1] <= 0 <= R["practice", 2][2]}
    print("\nChecks"); [print(f"  {'pass' if ok else 'FAIL'}  {name}") for name, ok in tests.items()]
    held = show("nine people", [1] * 9) is None
    print(f"  {'pass' if held else 'FAIL'}  groups under ten are held back")
    sys.exit(0 if all(tests.values()) and held else 1)

if __name__ == "__main__":
    if len(sys.argv) != 2: sys.exit(__doc__)
    if sys.argv[1] == "--check": check()
    with open(sys.argv[1], newline="", encoding="utf-8-sig") as f: analyse(list(csv.DictReader(f)))
