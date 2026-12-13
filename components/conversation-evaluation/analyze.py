"""Analysis of conversation evaluation ratings.

Input: a JSONL file, one rating per line. Each rating has the keys of prompt.md, plus
`meeting_id`, `at` (local start time, `YYYY-MM-DDTHH:MM`), and `tag` (the name of the rating pass).

Usage:
    python3 analyze.py ratings.jsonl --main haiku-a --retest haiku-b --reference opus

Output: a text report. `--csv FILE` also writes one row per meeting of the main pass.

Scores:
    composite  mean of the 10 dimensions
    thinking   mean of tracking, question_quality, reasoning, memory, engagement
    delivery   mean of clarity, structure, fluency, conciseness, word_precision
    *_adj      the score minus the mean of its context (same meeting type and language)
    *_day      the adjusted score minus the mean of its day
"""
import argparse
import csv
import json
import random
import statistics as st
from collections import defaultdict
from datetime import datetime

THINKING = ["tracking", "question_quality", "reasoning", "memory", "engagement"]
DELIVERY = ["clarity", "structure", "fluency", "conciseness", "word_precision"]
DIMS = DELIVERY + THINKING
SCORES = ["composite", "thinking", "delivery", "overall", "lapses_n"]
MEASURED = ["talk_share_pct", "speech_rate_wpm"]


def mean_of(r, keys):
    vals = [r[k] for k in keys if r.get(k) is not None]
    return sum(vals) / len(vals) if vals else None


def load(path):
    passes = defaultdict(dict)
    for line in open(path):
        r = json.loads(line)
        if not r.get("ratable") or sum(r.get(d) is not None for d in DIMS) < 6:
            continue
        r["composite"] = mean_of(r, DIMS)
        r["thinking"] = mean_of(r, THINKING)
        r["delivery"] = mean_of(r, DELIVERY)
        r["lapses_n"] = len(r["lapses"])
        r["t"] = datetime.strptime(r["at"], "%Y-%m-%dT%H:%M")
        r["hour"] = r["t"].hour + r["t"].minute / 60
        passes[r["tag"]][r["meeting_id"]] = r
    for rs in passes.values():
        add_context(sorted(rs.values(), key=lambda r: r["t"]))
    return passes


def add_context(rows):
    days = defaultdict(list)
    for r in rows:
        days[r["t"].date()].append(r)
    for rs in days.values():
        for n, r in enumerate(rs):
            r["nth"] = n + 1
    for k in SCORES:
        ctx = defaultdict(list)
        for r in rows:
            ctx[(r["meeting_type"], r["language"])].append(r[k])
        for r in rows:
            r[k + "_adj"] = r[k] - st.mean(ctx[(r["meeting_type"], r["language"])])
    for rs in days.values():
        for k in [s + "_adj" for s in SCORES] + ["hour", "nth"]:
            m = st.mean(r[k] for r in rs)
            for r in rs:
                r[k.replace("_adj", "") + "_day"] = r[k] - m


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


def spearman(xs, ys):
    xs, ys = ranks(xs), ranks(ys)
    if len(xs) < 3 or st.pstdev(xs) == 0 or st.pstdev(ys) == 0:
        return float("nan")
    mx, my = st.mean(xs), st.mean(ys)
    cov = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    return cov / (len(xs) * st.pstdev(xs) * st.pstdev(ys))


def spearman_p(xs, ys, rounds=4000):
    """Spearman correlation and its permutation p-value."""
    rho = spearman(xs, ys)
    ys = list(ys)
    rng = random.Random(1)
    hits = 0
    for _ in range(rounds):
        rng.shuffle(ys)
        hits += abs(spearman(xs, ys)) >= abs(rho)
    return rho, hits / rounds


def agreement(a, b, title):
    ids = sorted(set(a) & set(b))
    print(f"\n## {title} (n = {len(ids)} meetings)\n")
    print(f"{'value':18} {'n':>3} {'spearman':>8} {'mean A':>7} {'mean B':>7} {'|diff|':>6} {'sd A':>5}")
    for k in DIMS + SCORES + MEASURED:
        pairs = [(a[i][k], b[i][k]) for i in ids if a[i].get(k) is not None and b[i].get(k) is not None]
        if len(pairs) < 3:
            continue
        xs, ys = zip(*pairs)
        print(f"{k:18} {len(pairs):3d} {spearman(xs, ys):8.2f} {st.mean(xs):7.2f} {st.mean(ys):7.2f} "
              f"{st.mean(abs(x - y) for x, y in pairs):6.2f} {st.pstdev(xs):5.2f}")
    for k in ("language", "meeting_type", "subject_role"):
        print(f"{k:18} same label in {sum(a[i][k] == b[i][k] for i in ids)} of {len(ids)}")


def table(rows, key, label, order=None):
    cols = ["composite", "thinking", "delivery", "thinking_adj", "delivery_adj", "lapses_n"]
    groups = defaultdict(list)
    for r in rows:
        groups[key(r)].append(r)
    print(f"\n{label:12} {'n':>3} " + " ".join(f"{c:>12}" for c in cols))
    for g in order or sorted(groups):
        if g in groups:
            print(f"{str(g):12} {len(groups[g]):3d} "
                  + " ".join(f"{st.mean(r[c] for r in groups[g]):12.2f}" for c in cols))


def hour_bucket(r):
    h = r["t"].hour
    return "11-13" if h < 14 else "14-16" if h < 17 else "17-19" if h < 20 else "20-23"


def nth_bucket(r):
    return ["01-03", "04-06", "07-09", "10+"][min((r["nth"] - 1) // 3, 3)]


def patterns(main):
    rows = sorted(main.values(), key=lambda r: r["t"])
    comp = [r["composite"] for r in rows]
    print(f"\n## Patterns in the main pass (n = {len(rows)} meetings)\n")
    print(f"composite: mean {st.mean(comp):.2f}, sd {st.pstdev(comp):.2f}, min {min(comp):.2f}, max {max(comp):.2f}")
    table(rows, hour_bucket, "hour")
    table(rows, nth_bucket, "nth meeting")
    table(rows, lambda r: r["t"].strftime("%a"), "weekday", order=["Mon", "Tue", "Wed", "Thu", "Fri"])
    table(rows, lambda r: r["t"].strftime("%G-W%V"), "week")
    table(rows, lambda r: r["meeting_type"], "type")
    table(rows, lambda r: r["language"], "language")

    print("\nSpearman correlation (permutation p-value) with the start hour and with the position in")
    print("the day. `adj`: adjusted for meeting type and language. `day`: also inside the day only.\n")
    print(f"{'score':10} {'hour, adj':>14} {'nth, adj':>14} {'hour, day':>14} {'nth, day':>14}")
    for k in SCORES:
        cells = []
        for x, y in (("hour", k + "_adj"), ("nth", k + "_adj"), ("hour_day", k + "_day"), ("nth_day", k + "_day")):
            rho, p = spearman_p([r[x] for r in rows], [r[y] for r in rows])
            cells.append(f"{rho:+.2f} ({p:.3f})")
        print(f"{k:10} " + " ".join(f"{c:>14}" for c in cells))

    halves = [(r["first_half"], r["second_half"]) for r in rows
              if r.get("first_half") is not None and r.get("second_half") is not None]
    print(f"\nInside a meeting: first half {st.mean(a for a, _ in halves):.2f}, "
          f"second half {st.mean(b for _, b in halves):.2f}, "
          f"lower second half in {sum(b < a for a, b in halves)} of {len(halves)}")

    days = defaultdict(list)
    for r in rows:
        days[r["t"].date()].append(r)
    print(f"\n{'day':10} {'n':>3} {'first':>5} {'last':>5} {'composite':>9} {'thinking_adj':>12} {'delivery_adj':>12}")
    for d, rs in sorted(days.items()):
        print(f"{d.strftime('%a %m-%d'):10} {len(rs):3d} {rs[0]['t'].strftime('%H:%M'):>5} "
              f"{rs[-1]['t'].strftime('%H:%M'):>5} {st.mean(r['composite'] for r in rs):9.2f} "
              f"{st.mean(r['thinking_adj'] for r in rs):12.2f} {st.mean(r['delivery_adj'] for r in rs):12.2f}")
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
    rows = patterns(passes[a.main])
    if a.csv:
        cols = (["meeting_id", "at", "meeting_type", "language", "subject_role", "nth"] + DIMS + SCORES
                + [s + "_adj" for s in SCORES] + MEASURED)
        with open(a.csv, "w", newline="") as f:
            w = csv.DictWriter(f, cols, extrasaction="ignore")
            w.writeheader()
            w.writerows(rows)
