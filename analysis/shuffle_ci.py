"""Page 9 extension 4: more date shuffles, so "beyond chance" gets a range, also for real bursts.

Usage (from the repo root, needs data/):
    python analysis/shuffle_ci.py bakery 20      # also cjtype, hmtype, retail (retail takes longer)
Writes analysis/out/overview/shuffle_<dataset>.csv (one row per shuffle) and prints a summary.

Same mining as run_experiments.py (same CONFIG, same M2 rules, same shuffle: basket days permuted,
baskets per day kept). For the real data and for every shuffle it counts
    hidden  = multi-item M2 patterns not in M0
    bursts  = hidden patterns with rise >= RISE_MIN (rise = peak local support / global support)
and reports beyond chance = 1 - shuffled / real, with the 2.5-97.5% range over the shuffles.
"""
import sys
from math import ceil
from pathlib import Path

import numpy as np
import pandas as pd

from datasets import customers, load
from mining import fpgrowth, window_sums
from run_experiments import CONFIG, multi, run_m2

RISE_MIN = 2.0
OUT = Path(__file__).parent / "out" / "overview"


def rise_of(p, tids, day, T, W, N):
    tp = tids[p[0]]
    for i in p[1:]:
        tp = np.intersect1d(tp, tids[i], assume_unique=True)
    tot = window_sums(np.bincount(day, minlength=T), W)
    win = window_sums(np.bincount(day[tp], minlength=T), W)
    return (win / np.maximum(tot, 1)).max() / (len(tp) / N)


def counts(data, day, m0, cfg, cust_id):
    W, N = cfg["W"], len(data.baskets)
    res = run_m2(data, data.tids, day, W, cfg, cust_id)
    hidden = sorted(multi(res.starts) - m0)
    rises = np.array([rise_of(p, data.tids, day, data.T, W, N) for p in hidden])
    return len(hidden), int((rises >= RISE_MIN).sum())


def run(data, cfg, cust_id, k, seed=0):
    m0 = set(fpgrowth(data.baskets, ceil(cfg["rho"] * len(data.baskets)), cfg["max_len"]))
    real_h, real_b = counts(data, data.day, m0, cfg, cust_id)
    rng = np.random.default_rng(seed)
    rows = []
    for s in range(k):
        h, b = counts(data, rng.permutation(data.day), m0, cfg, cust_id)
        rows.append(dict(shuffle=s, hidden=h, bursts=b))
        print(f"  shuffle {s + 1}/{k}: hidden {h}, bursts {b}", flush=True)
    return real_h, real_b, pd.DataFrame(rows)


def summary(real, sh):
    bc = 1 - sh / max(real, 1)
    return dict(real=real, shuffled_mean=round(float(sh.mean()), 1),
                shuffled_sd=round(float(sh.std(ddof=1)), 1) if len(sh) > 1 else 0.0,
                beyond_chance=round(float(bc.mean()), 3), lo=round(float(np.quantile(bc, 0.025)), 3),
                hi=round(float(np.quantile(bc, 0.975)), 3))


def main(name, k):
    cfg = CONFIG[name]
    data = load(name)
    cust = customers(data)
    cust_id = None if cust is None else pd.factorize(pd.Series(cust).fillna("?"))[0]
    real_h, real_b, df = run(data, cfg, cust_id, k)
    OUT.mkdir(parents=True, exist_ok=True)
    df.to_csv(OUT / f"shuffle_{name}.csv", index=False)
    res = pd.DataFrame({"hidden": summary(real_h, df["hidden"].to_numpy()),
                        f"bursts (rise >= {RISE_MIN:g})": summary(real_b, df["bursts"].to_numpy())}).T
    print(f"\n{name}, W={cfg['W']}, {k} shuffles\n{res.to_string()}")
    res.to_csv(OUT / f"shuffle_{name}_summary.csv")


if __name__ == "__main__":
    main(sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 20)
