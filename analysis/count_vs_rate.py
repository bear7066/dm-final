"""Step 2 of the traffic check: count-based vs rate-based dense intervals.

A window of W days starting at day l is dense for an itemset when
    count rule:  occurrences in the window >= sigma
    rate rule:   occurrences / invoices in the window >= rho
The two rules agree in a window with median traffic: sigma = rho * median(invoices per window).
A day is covered by an itemset's dense intervals if any dense window contains it.

Itemsets: single items and pairs (enough to see whether the two rules disagree).

Usage:
    python analysis/count_vs_rate.py        # needs data/transactions.csv (built by weekly_orders.py)
Outputs: analysis/out/count_vs_rate.csv
"""
from collections import Counter
from itertools import combinations
from pathlib import Path

import numpy as np
import pandas as pd

from common import load

OUT = Path(__file__).parent / "out"
MIN_ITEM = 100   # an item must appear in at least this many invoices
MIN_PAIR = 30    # a pair must appear in at least this many invoices
SETTINGS = [(7, 0.01), (7, 0.02), (30, 0.01), (30, 0.02)]  # (W days, rho)


def daily_counts(df: pd.DataFrame):
    """Return (labels, sizes, C, n): C[i, t] = invoices on day t containing itemset i; n[t] = invoices on day t."""
    df = df.drop_duplicates(["Invoice", "StockCode"])
    inv_day = df.groupby("Invoice")["InvoiceDate"].min().dt.normalize()
    day0 = inv_day.min()
    T = (inv_day.max() - day0).days + 1
    n = np.bincount((inv_day - day0).dt.days, minlength=T)

    freq = df["StockCode"].value_counts()
    df = df[df["StockCode"].isin(freq[freq >= MIN_ITEM].index)]
    baskets = df.groupby("Invoice")["StockCode"].apply(sorted)
    days = (inv_day.loc[baskets.index] - day0).dt.days.to_numpy()

    pair_freq = Counter()
    for items in baskets:
        pair_freq.update(combinations(items, 2))
    keep = {p for p, c in pair_freq.items() if c >= MIN_PAIR}

    index: dict = {}
    rows, cols = [], []
    for items, d in zip(baskets, days):
        for key in items:
            rows.append(index.setdefault(key, len(index))); cols.append(d)
        for key in combinations(items, 2):
            if key in keep:
                rows.append(index.setdefault(key, len(index))); cols.append(d)
    C = np.zeros((len(index), T), dtype=np.int32)
    np.add.at(C, (rows, cols), 1)
    labels = list(index)
    sizes = np.array([1 if isinstance(k, str) else 2 for k in labels])
    return labels, sizes, C, n, day0


def window_sums(x: np.ndarray, W: int) -> np.ndarray:
    """Sum over [l, l+W) for every start l, along the last axis."""
    c = np.cumsum(np.concatenate([np.zeros(x.shape[:-1] + (1,), dtype=np.int64), x], axis=-1), axis=-1)
    return c[..., W:] - c[..., :-W]


def covered_days(dense: np.ndarray, W: int, T: int) -> np.ndarray:
    """Day d is covered if a dense window starts in [d-W+1, d]."""
    padded = np.zeros(dense.shape[:-1] + (T + W - 1,), dtype=np.int64)
    padded[..., W - 1:W - 1 + dense.shape[-1]] = dense
    return window_sums(padded, W) > 0


def main() -> None:
    labels, sizes, C, n, day0 = daily_counts(load())
    T = len(n)
    months = (day0 + pd.to_timedelta(np.arange(T), unit="D")).month.to_numpy()
    peak = (months == 11) | (months == 12)
    print(f"days: {T}   itemsets: {len(labels):,} ({(sizes == 1).sum():,} items, {(sizes == 2).sum():,} pairs)")

    rows = []
    for W, rho in SETTINGS:
        total = window_sums(n, W)
        sigma = int(round(rho * np.median(total)))
        cnt = window_sums(C, W)
        by_count = covered_days(cnt >= sigma, W, T)
        by_rate = covered_days((cnt >= rho * total) & (total > 0), W, T)

        for size, name in ((1, "items"), (2, "pairs")):
            m = sizes == size
            a, b = by_count[m], by_rate[m]
            any_a, any_b = a.any(1), b.any(1)
            inter, union = (a & b).sum(1), (a | b).sum(1)
            has = union > 0
            only_a, only_b = a & ~b, b & ~a
            rows.append({
                "W": W, "rho": rho, "sigma": sigma, "itemsets": name,
                "dense_by_count": int(any_a.sum()), "dense_by_rate": int(any_b.sum()),
                "count_only_itemsets": int((any_a & ~any_b).sum()),
                "rate_only_itemsets": int((any_b & ~any_a).sum()),
                "mean_jaccard_days": round(float((inter[has] / union[has]).mean()), 3) if has.any() else None,
                "day_overlap": round(float(inter.sum() / union.sum()), 3) if union.sum() else None,
                "count_only_days_in_NovDec": round(float(only_a[:, peak].sum() / max(only_a.sum(), 1)), 3),
                "rate_only_days_in_NovDec": round(float(only_b[:, peak].sum() / max(only_b.sum(), 1)), 3),
            })

    res = pd.DataFrame(rows)
    OUT.mkdir(exist_ok=True)
    res.to_csv(OUT / "count_vs_rate.csv", index=False)
    with pd.option_context("display.width", 250, "display.max_columns", None):
        print(res.to_string(index=False))
    print(f"share of all days that are in Nov or Dec: {peak.mean():.3f}")


if __name__ == "__main__":
    main()
