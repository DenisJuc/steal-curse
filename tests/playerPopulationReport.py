"""Summarise tests/playerPopulation runs (Dec 7 2026): retention, fun, milestone timings, game
passes, and GPT 6.2's 1-10 rubric. Evidence: SIMULATION only.

Run: python tests/playerPopulationReport.py work/pop
Reads pop_*.jsonl, rep_*.jsonl and pass_<Arm>.jsonl from that folder; prints markdown.
"""

import glob
import json
import math
import os
import random
import sys
from collections import Counter, defaultdict

FOLDER = sys.argv[1] if len(sys.argv) > 1 else "work/pop"
ARCHS = ["Tourist", "Casual", "Regular", "AfkFarmer", "Hunter"]
TIERS = ["Rare", "Epic", "Legendary", "Mythic", "Celestial", "Cosmic"]


def load(pattern):
    rows = []
    for path in sorted(glob.glob(os.path.join(FOLDER, pattern))):
        with open(path, encoding="utf-8") as f:
            rows += [json.loads(line) for line in f if line.strip()]
    return rows


def score(x, anchors):
    """Piecewise linear through (a,1), (b,5), (c,10), clipped to 1-10 (anchors either way)."""
    a, b, c = anchors
    if a > c:
        a, b, c, x = -a, -b, -c, -x
    if x <= a:
        return 1.0
    if x >= c:
        return 10.0
    if x <= b:
        return 1 + 4 * (x - a) / (b - a)
    return 5 + 5 * (x - b) / (c - b)


def pct(values, q):
    if not values:
        return None
    v = sorted(values)
    i = (len(v) - 1) * q
    lo, hi = math.floor(i), math.ceil(i)
    return v[lo] + (v[hi] - v[lo]) * (i - lo)


def fmt_min(m):
    if m is None or m == math.inf:
        return "never"
    if m < 90:
        return f"{m:.0f} min"
    return f"{m / 60:.1f} h"


def pc(x):
    return f"{100 * x:.1f}%"


def listify(v):
    return v if isinstance(v, list) else []


def dictify(v):
    return v if isinstance(v, dict) else {}


def rt(p, k):
    r = listify(p.get("RT"))
    return r[k - 1] if len(r) >= k else None


def milestone_min(p, key):
    if key == "first_purchase":
        return p.get("FirstBuy")
    if key.startswith("R"):
        return rt(p, int(key[1:]))
    if key == "tree":
        return p.get("Tree")
    if key == "slot4":
        return p.get("Slot4")
    return dictify(p.get("FT")).get(key)


def day_of(p, minute):
    """Calendar day on which the player's connected minutes reach `minute`."""
    if minute is None:
        return None
    total = 0
    for s in listify(p.get("S")):
        total += s.get("Play") or 0
        if total + 1e-6 >= minute:
            return s["D"]
    return None


def retention(rows, n):
    return sum(1 for p in rows if n in listify(p.get("Days"))) / max(1, len(rows))


def boot_ci(rows, n, reps=400):
    random.seed(n)
    vals = []
    for _ in range(reps):
        sample = [random.choice(rows) for _ in rows]
        vals.append(retention(sample, n))
    return pct(vals, 0.025), pct(vals, 0.975)


out = []
w = out.append

# ---------------------------------------------------------------- population (quits on)
pop = load("pop_*.jsonl")
if pop:
    w(f"## Population: {len(pop)} new players, 31 days, quitting on\n")
    counts = Counter(p["A"] for p in pop)
    w("| Archetype | Share | D1 | D7 | D30 | Median play (total) | p90 play | Quit bored / drift / far |")
    w("|---|---|---|---|---|---|---|---|")
    for a in ARCHS + ["All"]:
        rows = pop if a == "All" else [p for p in pop if p["A"] == a]
        if not rows:
            continue
        play = [p["PlayMin"] for p in rows]
        reasons = Counter(p["Quit"] for p in rows)
        quits = max(1, sum(v for k, v in reasons.items() if k not in ("survived", "cap")))
        w(
            f"| {a} | {pc(len(rows) / len(pop))} | {pc(retention(rows, 1))} | {pc(retention(rows, 7))} | "
            f"{pc(retention(rows, 30))} | {fmt_min(pct(play, 0.5))} | {fmt_min(pct(play, 0.9))} | "
            f"{pc(reasons['bored'] / quits)} / {pc(reasons['drift'] / quits)} / {pc(reasons['far'] / quits)} |"
        )
    cis = {n: boot_ci(pop, n) for n in (1, 7, 30)}
    w("")
    w(
        "95% intervals (all players): "
        + ", ".join(f"D{n} {pc(lo)}-{pc(hi)}" for n, (lo, hi) in cis.items())
    )
    w("Benchmarks (GPT 6.2): average simulator 12% / 2.5% / 0.9%; top 1% of Roblox 22.2% / 9.1% / 4.7%.\n")

    # Reach by day (all entrants).
    w("### Share of ALL new players who reached each milestone by day 0 / 7 / 30\n")
    w("| Milestone | Day 0 | By day 7 | By day 30 |")
    w("|---|---|---|---|")
    keys = [("First purchase", "first_purchase"), ("Rebirth 1", "R1"), ("Rebirth 3", "R3"), ("Rebirth 5", "R5"),
            ("Rebirth 10", "R10"), ("Rebirth 16", "R16"), ("4th pedestal", "slot4"), ("Skill tree done", "tree")]
    keys += [(f"First {t}", t) for t in ["Epic", "Legendary", "Mythic", "Celestial"]]
    for label, key in keys:
        cells = []
        for limit in (0, 7, 30):
            got = 0
            for p in pop:
                d = day_of(p, milestone_min(p, key))
                if d is not None and d <= limit:
                    got += 1
            cells.append(pc(got / len(pop)))
        w(f"| {label} | " + " | ".join(cells) + " |")
    w("")

    # Where players drop: of those who reached Rebirth k, how many never reached k+1 and quit.
    w("### Where players stop (quit before the next Rebirth)\n")
    w("| Last Rebirth reached | Players who quit there | Share of all quits | Median play when they quit |")
    w("|---|---|---|---|")
    quitters = [p for p in pop if p["Quit"] not in ("survived", "cap")]
    bands = [(0, 0), (1, 1), (2, 2), (3, 4), (5, 7), (8, 11), (12, 15), (16, 99)]
    for lo, hi in bands:
        rows = [p for p in quitters if lo <= p["Reb"] <= hi]
        label = f"{lo}" if lo == hi else (f"{lo}+" if hi == 99 else f"{lo}-{hi}")
        w(f"| {label} | {len(rows)} | {pc(len(rows) / max(1, len(quitters)))} | "
          f"{fmt_min(pct([p['PlayMin'] for p in rows], 0.5))} |")
    w("")

    # Session experience by stage.
    w("### How sessions feel by stage (all sessions)\n")
    w("| Stage (Rebirths at session end) | Sessions | Reward pts / 10 min | Longest dry spell p50 | Ended early (bored) | Experience score S (0 = average game) |")
    w("|---|---|---|---|---|---|")
    stage = defaultdict(list)
    for p in pop:
        for s in listify(p.get("S")):
            r = s["Reb"]
            key = "0" if r == 0 else "1-4" if r <= 4 else "5-9" if r <= 9 else "10-15" if r <= 15 else "16+"
            stage[key].append(s)
    for key in ["0", "1-4", "5-9", "10-15", "16+"]:
        ss = stage.get(key, [])
        if not ss:
            continue
        w(f"| {key} | {len(ss)} | {pct([s['R'] for s in ss], 0.5):.1f} | {pct([s['Dry'] for s in ss], 0.5):.0f} min | "
          f"{pc(sum(1 for s in ss if s['Early']) / len(ss))} | {sum(s['S'] for s in ss) / len(ss):+.2f} |")
    w("")

    # Fun rubric (first 30 attended minutes up to day 7).
    att = sum(dictify(p.get("Fun")).get("A", 0) for p in pop)
    mm = sum(dictify(p.get("Fun")).get("M", 0) for p in pop)
    dry = [g for p in pop for g in listify(dictify(p.get("Fun")).get("G"))]
    first2 = sum(1 for p in pop if dictify(p.get("Fun")).get("First2")) / len(pop)
    density = 10 * mm / max(1, att)
    dry90 = pct(dry, 0.9) or 0
    fun_parts = [score(density, [0.5, 2.0, 5.0]), score(dry90, [12, 5, 1.5]), score(first2, [0.25, 0.65, 0.90])]
    fun_score = 0.45 * fun_parts[0] + 0.35 * fun_parts[1] + 0.20 * fun_parts[2]
    ret = [retention(pop, n) for n in (1, 7, 30)]
    ret_parts = [score(ret[0], [0.04, 0.12, 0.222]), score(ret[1], [0.005, 0.025, 0.091]),
                 score(ret[2], [0.001, 0.009, 0.047])]
    ret_score = 0.45 * ret_parts[0] + 0.35 * ret_parts[1] + 0.20 * ret_parts[2]
    w("### Fun (first 30 minutes of play in week 1)\n")
    w(f"- Good moments per 10 minutes: {density:.1f} (score {fun_parts[0]:.1f})")
    w(f"- 90th-percentile wait since the last good moment: {dry90:.0f} min (score {fun_parts[1]:.1f})")
    w(f"- New players with a good moment in their first 2 minutes: {pc(first2)} (score {fun_parts[2]:.1f})")
    w(f"- **Fun score {fun_score:.1f} / 10**; **retention score {ret_score:.1f} / 10**\n")
else:
    fun_score = ret_score = None

# ---------------------------------------------------------------- replay (nobody quits for good)
rep = load("rep_*.jsonl")
if rep:
    w(f"## Pacing replay: {len(rep)} committed players (no tourists, no passes, nobody quits for good)\n")
    w("Timings are connected minutes (AFK included), median of all players (unreached = never).\n")
    spec = [
        ("First worthwhile purchase", "first_purchase", 0.5, 3, 0.75, 0.16),
        ("Rebirth 1", "R1", 10, 22, 0.65, 0.18),
        ("Rebirth 5", "R5", 150, 270, 0.60, 0.13),
        ("Rebirth 16", "R16", 1440, 2280, 0.55, 0.09),
        ("First Mythic", "Mythic", 120, 240, 0.60, 0.15),
        ("First Celestial", "Celestial", 900, 1800, 0.55, 0.09),
        ("Skill tree done", "tree", 360, 660, 0.60, 0.10),
        ("4th pedestal", "slot4", 8, 35, 0.65, 0.10),
    ]
    w("| Milestone | Target band | p10 / median / p90 | Reached by band end | Median calendar day | Verdict |")
    w("|---|---|---|---|---|---|")
    total_w, total_s = 0, 0
    for label, key, lo, hi, need, weight in spec:
        vals = [milestone_min(p, key) for p in rep]
        full = [v if v is not None else math.inf for v in vals]
        t50 = pct(full, 0.5)
        reach = sum(1 for v in vals if v is not None and v <= hi) / len(rep)
        days = [day_of(p, milestone_min(p, key)) for p in rep]
        days = [d for d in days if d is not None]
        if t50 == math.inf or t50 > hi:
            verdict = "too late"
        elif t50 < lo:
            verdict = "too early"
        elif reach < need:
            verdict = "uneven"
        else:
            verdict = "works"
        ratio = 3 if t50 == math.inf else max(1, lo / max(t50, 1e-6), t50 / hi)
        timing = 1.0 if t50 == math.inf else score(ratio, [3, 1.5, 1])
        ms = 0.6 * timing + 0.4 * score(reach / need, [0, 0.75, 1.25])
        total_w += weight
        total_s += weight * ms
        w(f"| {label} | {fmt_min(lo)} - {fmt_min(hi)} | {fmt_min(pct(full, 0.1))} / {fmt_min(t50)} / {fmt_min(pct(full, 0.9))} | "
          f"{pc(reach)} | {('day ' + str(int(pct(days, 0.5)))) if days else '-'} | {verdict} |")
    milestone_score = total_s / total_w
    gaps = [abs(g) for p in rep for g in listify(p.get("Gaps"))]
    gap90 = pct(gaps, 0.9) or 0
    empty = sum(listify(p.get("Empty"))[0] for p in rep if len(listify(p.get("Empty"))) == 2)
    after = sum(listify(p.get("Empty"))[1] for p in rep if len(listify(p.get("Empty"))) == 2)
    empty_frac = empty / max(1, after)
    prog_score = 0.5 * milestone_score + 0.3 * score(gap90, [25, 10, 4]) + 0.2 * score(empty_frac, [0.60, 0.25, 0.05])
    w("")
    w(f"- Attended minutes between progress moments (purchase, slot, Rebirth), Rebirth 1-16: "
      f"median {pct(gaps, 0.5):.0f}, p90 {gap90:.0f}, p99 {pct(gaps, 0.99):.0f}")
    w(f"- Attended time with nothing left to buy except the next Rebirth: {pc(empty_frac)}")
    w(f"- **Progression score {prog_score:.1f} / 10** (milestones {milestone_score:.1f}, gaps "
      f"{score(gap90, [25, 10, 4]):.1f}, empty shop {score(empty_frac, [0.60, 0.25, 0.05]):.1f})\n")

    w("### Where CE comes from (replay, share of all CE earned)\n")
    w("| Archetype | Pedestals | Offline | Sell | Gifts | Bounties | Offerings |")
    w("|---|---|---|---|---|---|---|")
    for a in ARCHS[1:] + ["All"]:
        rows = [p for p in rep if a == "All" or p["A"] == a]
        tot = defaultdict(float)
        for p in rows:
            for k, v in dictify(p.get("Src")).items():
                tot[k] += v
        allce = max(1e-9, sum(tot.values()))
        if rows:
            w(f"| {a} | " + " | ".join(pc(tot[k] / allce) for k in
              ["Pedestal", "Offline", "Sell", "Gifts", "Bounties", "Offerings"]) + " |")
    w("")
    w("### Rebirth timeline (replay, connected time and calendar day, median)\n")
    w("| Rebirth | Median time | Median day | Reached |")
    w("|---|---|---|---|")
    for k in [1, 2, 3, 5, 8, 10, 12, 14, 16, 20]:
        vals = [rt(p, k) for p in rep]
        full = [v if v is not None else math.inf for v in vals]
        days = [day_of(p, v) for p, v in zip(rep, vals) if v is not None]
        days = [d for d in days if d is not None]
        w(f"| {k} | {fmt_min(pct(full, 0.5))} | {('day ' + str(int(pct(days, 0.5)))) if days else '-'} | "
          f"{pc(sum(1 for v in vals if v is not None) / len(rep))} |")
    w("")
    w("### By archetype (replay medians)\n")
    w("| Archetype | Players | Rebirth 1 | Rebirth 5 | Rebirth 16 | Mythic | Celestial | Days to Rebirth 16 |")
    w("|---|---|---|---|---|---|---|---|")
    for a in ARCHS[1:]:
        rows = [p for p in rep if p["A"] == a]
        if not rows:
            continue

        def med(key):
            return fmt_min(pct([milestone_min(p, key) or math.inf for p in rows], 0.5))

        d16 = [day_of(p, rt(p, 16)) for p in rows if rt(p, 16)]
        d16 = [d for d in d16 if d is not None]
        w(f"| {a} | {len(rows)} | {med('R1')} | {med('R5')} | {med('R16')} | {med('Mythic')} | {med('Celestial')} | "
          f"{('day ' + str(int(pct(d16, 0.5)))) if d16 else '-'} |")
    w("")
else:
    prog_score = None

# ---------------------------------------------------------------- game passes
arms = {}
for arm in ["Free", "Luck", "Rolls", "Income", "AutoEquip", "All"]:
    rows = load(f"pass_{arm}.jsonl")
    if rows:
        arms[arm] = rows
if "Free" in arms:
    w(f"## Game passes: the same {len(arms['Free'])} players with and without each pass (bought at minute 20)\n")

    def stats(rows):
        r1 = sum(min(60, rt(p, 1) or 60) for p in rows) / len(rows)
        r5 = sum(min(540, rt(p, 5) or 540) for p in rows) / len(rows)
        rp = sum(p.get("RP180", 0) for p in rows) / len(rows)
        return r1, r5, rp

    base = stats(arms["Free"])
    w("| Pass | Rebirth 1 (avg, cap 60m) | Rebirth 5 (avg, cap 9h) | Rare+ relics by 3 h | R1 saved | R5 saved | Rare+ gain | Score |")
    w("|---|---|---|---|---|---|---|---|")
    pass_scores = {}
    for arm, rows in arms.items():
        s = stats(rows)
        eff = [(base[0] - s[0]) / max(1, base[0]), (base[1] - s[1]) / max(1, base[1]), (s[2] - base[2]) / max(1, base[2])]
        # Manual equips saved is not measured; its 0.15 weight is spread over the other three.
        sc = (0.30 * score(eff[0], [0, 0.15, 0.40]) + 0.35 * score(eff[1], [0, 0.15, 0.40])
              + 0.20 * score(eff[2], [0, 0.15, 0.40])) / 0.85
        pass_scores[arm] = sc
        w(f"| {arm} | {s[0]:.1f} min | {fmt_min(s[1])} | {s[2]:.1f} | {pc(eff[0])} | {pc(eff[1])} | {pc(eff[2])} | "
          f"{sc:.1f} |")
    singles = [pass_scores[a] for a in ["Luck", "Rolls", "Income", "AutoEquip"] if a in pass_scores]
    money = 0.65 * max(singles) + 0.35 * pass_scores.get("All", max(singles)) if singles else None
    if money is not None:
        w(f"\n- **Pass pull score {money:.1f} / 10** (how much passes change the game; not conversion)\n")
else:
    money = None

w("## Scores (GPT 6.2 rubric, 1-10)\n")
for label, value in [("Fun", fun_score), ("Progression feel", prog_score), ("Retention", ret_score),
                     ("Pass pull", money)]:
    if value is not None:
        w(f"- {label}: **{value:.1f}**")
print("\n".join(out))
