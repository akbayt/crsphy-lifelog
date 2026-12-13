"""Analysis of conversation evaluation ratings.

Input: a JSONL file, one rating per line. Each rating has the keys of prompt.md, plus
`meeting_id`, `at` (local start time, `YYYY-MM-DDTHH:MM`), and `tag` (the name of the rating pass).

Usage:
    python3 analyze.py ratings.jsonl --main haiku-a --retest haiku-b --reference opus

Output: a text report. `--csv FILE` also writes one row per meeting of the main pass.
"""
import argparse
import csv
import json
import statistics as st
from collections import defaultdict
from datetime import datetime

DIMS = ["clarity", "structure", "fluency", "conciseness", "word_precision", "tracking",
        "question_quality", "reasoning", "memory", "engagement"]
EXTRA = ["overall", "composite", "lapses_n", "talk_share_pct", "speech_rate_wpm"]


def load(path):
    passes = defaultdict(dict)
    for line in open(path):
        r = json.loads(line)
        if not r.get("ratable"):
            continue
        vals = [r[d] for d in DIMS if r.get(d) is not None]
        if len(vals) < 6:
            continue
        r["composite"] = sum(vals) / len(vals)
        r["lapses_n"] = len(r["lapses"]) if isinstance(r.get("lapses"), list) else r.get("lapses")
        r["t"] = datetime.strptime(r["at"], "%Y-%m-%dT%H:%M")
        passes[r["tag"]][r["meeting_id"]] = r
    return passes


def ranks(xs):
    order = sorted(range(len(xs)), key=lambda i: xs[i])
    out = [0.0] * len(xs)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and xs[order[j + 1]] == xs[order[i]]:
            j += 1
        for k in range(i, j + 1):
            out[order[k]] = (i + j) / 2 + 1
        i = j + 1
    return out


def pearson(xs, ys):
    if len(xs) < 3 or st.pstdev(xs) == 0 or st.pstdev(ys) == 0:
        return float("nan")
    mx, my = st.mean(xs), st.mean(ys)
    cov = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    return cov / (len(xs) * st.pstdev(xs) * st.pstdev(ys))


def spearman(xs, ys):
    return pearson(ranks(xs), ranks(ys))


def agreement(a, b, title):
    ids = sorted(set(a) & set(b))
    print(f"\n## {title} (n = {len(ids)} meetings)\n")
    print(f"{'value':18} {'n':>3} {'spearman':>8} {'mean A':>7} {'mean B':>7} {'|diff|':>6} {'sd A':>5}")
    for k in DIMS + EXTRA:
        pairs = [(a[i][k], b[i][k]) for i in ids if a[i].get(k) is not None and b[i].get(k) is not None]
        if len(pairs) < 3:
            continue
        xs, ys = zip(*pairs)
        mad = st.mean(abs(x - y) for x, y in pairs)
        print(f"{k:18} {len(pairs):3d} {spearman(xs, ys):8.2f} {st.mean(xs):7.2f} {st.mean(ys):7.2f} "
              f"{mad:6.2f} {st.pstdev(xs):5.2f}")


def table(rows, key, label, value="composite", order=None):
    groups = defaultdict(list)
    for r in rows:
        groups[key(r)].append(r)
    print(f"\n{label:14} {'n':>3} {value:>9} {'adjusted':>8} {'overall':>7} {'lapses':>6}")
    for g in (order or sorted(groups)):
        rs = groups.get(g)
        if not rs:
            continue
        print(f"{str(g):14} {len(rs):3d} {st.mean(r[value] for r in rs):9.2f} "
              f"{st.mean(r['adjusted'] for r in rs):8.2f} {st.mean(r['overall'] for r in rs):7.2f} "
              f"{st.mean(r['lapses_n'] for r in rs):6.2f}")


def bucket(t):
    h = t.hour
    return "11-13" if h < 14 else "14-16" if h < 17 else "17-19" if h < 20 else "20-23"


def patterns(main):
    rows = sorted(main.values(), key=lambda r: r["t"])
    # Adjusted score: the composite minus the mean of its context (meeting type and language).
    ctx = defaultdict(list)
    for r in rows:
        ctx[(r["meeting_type"], r["language"])].append(r["composite"])
    for r in rows:
        r["adjusted"] = r["composite"] - st.mean(ctx[(r["meeting_type"], r["language"])])
    by_day = defaultdict(list)
    for r in rows:
        by_day[r["t"].date()].append(r)
    for rs in by_day.values():
        for n, r in enumerate(rs):
            r["nth"] = n + 1

    print(f"\n## Patterns in the main pass (n = {len(rows)} meetings)\n")
    comp = [r["composite"] for r in rows]
    print(f"composite: mean {st.mean(comp):.2f}, sd {st.pstdev(comp):.2f}, min {min(comp):.2f}, max {max(comp):.2f}")
    table(rows, lambda r: bucket(r["t"]), "hour")
    table(rows, lambda r: r["t"].strftime("%a"), "weekday", order=["Mon", "Tue", "Wed", "Thu", "Fri"])
    table(rows, lambda r: r["t"].strftime("%G-W%V"), "week")
    table(rows, lambda r: min(r["nth"], 10) // 3 * 3, "nth meeting")
    table(rows, lambda r: r["meeting_type"], "type")
    table(rows, lambda r: r["language"], "language")
    table(rows, lambda r: r["subject_role"], "role")

    hours = [r["t"].hour + r["t"].minute / 60 for r in rows]
    print("\nSpearman correlation with the start hour, and with the position in the day:")
    for k in DIMS + ["overall", "composite", "adjusted", "lapses_n"]:
        ok = [(h, r["nth"], r[k]) for h, r in zip(hours, rows) if r.get(k) is not None]
        hs, ns, vs = zip(*ok)
        print(f"  {k:18} hour {spearman(hs, vs):+.2f}   nth {spearman(ns, vs):+.2f}")

    halves = [(r["first_half"], r["second_half"]) for r in rows
              if r.get("first_half") is not None and r.get("second_half") is not None]
    print(f"\nInside a meeting: first half {st.mean(a for a, _ in halves):.2f}, "
          f"second half {st.mean(b for _, b in halves):.2f}, "
          f"lower second half in {sum(b < a for a, b in halves)} of {len(halves)}")

    print(f"\n{'day':12} {'n':>3} {'first':>5} {'last':>5} {'composite':>9} {'adjusted':>8}")
    for d, rs in sorted(by_day.items()):
        print(f"{d.strftime('%a %m-%d'):12} {len(rs):3d} {rs[0]['t'].strftime('%H:%M'):>5} "
              f"{rs[-1]['t'].strftime('%H:%M'):>5} {st.mean(r['composite'] for r in rs):9.2f} "
              f"{st.mean(r['adjusted'] for r in rs):8.2f}")
    return rows


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("ratings")
    ap.add_argument("--main", required=True)
    ap.add_argument("--retest")
    ap.add_argument("--reference")
    ap.add_argument("--csv")
    a = ap.parse_args()
    passes = load(a.ratings)
    for tag, rs in passes.items():
        print(f"pass {tag}: {len(rs)} ratable meetings")
    if a.retest:
        agreement(passes[a.main], passes[a.retest], f"Same model two times: {a.main} and {a.retest}")
    if a.reference:
        agreement(passes[a.main], passes[a.reference], f"Model against reference: {a.main} and {a.reference}")
        if a.retest:
            agreement(passes[a.retest], passes[a.reference], f"Model against reference: {a.retest} and {a.reference}")
    rows = patterns(passes[a.main])
    if a.csv:
        cols = ["meeting_id", "at", "meeting_type", "language", "subject_role", "nth"] + DIMS + EXTRA + ["adjusted"]
        with open(a.csv, "w", newline="") as f:
            w = csv.DictWriter(f, cols, extrasaction="ignore")
            w.writeheader()
            w.writerows(rows)
