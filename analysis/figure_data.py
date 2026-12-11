"""Data for the report's explanatory figures: one real pattern, seen by M1, M2 (W = 7, 30, 90) and M4.

Usage:
    python analysis/figure_data.py          # needs analysis/out/retail/hidden.csv (run_experiments.py retail)
Output: analysis/out/retail/fig_example.json

The pattern is the hidden pattern (W = 30) with "Christmas" in its name that the most customers
bought in its dense intervals, so the choice does not depend on how the figure looks.
"""
import json
from math import ceil
from pathlib import Path

import numpy as np
import pandas as pd

from datasets import customers, load
from mining import distinct_in_windows, intervals, window_sums
from run_experiments import CONFIG

OUT = Path(__file__).parent / "out" / "retail"


def main() -> None:
    cfg = CONFIG["retail"]
    data = load("retail")
    cust = pd.factorize(pd.Series(customers(data)).fillna("?"))[0]
    tids, N, T = data.tids, len(data.baskets), data.T
    hid = pd.read_csv(OUT / "hidden.csv", dtype={"codes": str})
    pick = hid[hid["pattern"].str.contains("Christmas", case=False)].sort_values(
        ["customers_dense", "codes"], ascending=[False, True]).iloc[0]
    code_id = {c: i for i, c in enumerate(data.codes)}
    items = [code_id[c] for c in pick["codes"].split("+")]
    t = tids[items[0]]
    for i in items[1:]:
        t = np.intersect1d(t, tids[i], assume_unique=True)
    days = data.day[t]
    n_day = np.bincount(data.day, minlength=T)

    dense = {}
    for W in cfg["Ws"]:
        thr = np.maximum(cfg["rho"] * window_sums(n_day, W), cfg["sigma_min"])
        starts = (window_sums(np.bincount(days, minlength=T), W) >= thr) & \
                 (distinct_in_windows(cust[t], days, T, W) >= cfg["kappa"])
        dense[str(W)] = intervals(starts, W)

    month = pd.PeriodIndex([data.date(d) for d in data.day], freq="M")
    in_month = pd.Series(1, index=month[t]).groupby(level=0).sum()
    total = pd.Series(1, index=month).groupby(level=0).sum()
    m1 = [str(m) for m in total.index if in_month.get(m, 0) >= ceil(cfg["rho"] * total[m])]
    full = [m for m in total.index if m.start_time >= data.day0 and m.end_time.normalize() <= data.date(T - 1)]
    m4 = [mo for mo in range(1, 13)
          if len(ys := [m for m in full if m.month == mo]) >= 2 and all(str(m) in m1 for m in ys)]

    def day_of(date: str) -> int:
        return (pd.Timestamp(date) - data.day0).days

    out = dict(
        pattern=pick["pattern"], codes=pick["codes"], T=T, day0=str(data.day0.date()),
        global_support=len(t) / N, purchases=sorted(map(int, days)),
        dense=dense, m1_months=m1, m4_months=m4,
        # Christmas 2011 view: Aug 1 .. Dec 9 (end of data), lead-up window as used for Q2
        view=dict(start=day_of("2011-08-01"), end=T - 1,
                  month_starts={m: day_of(f"2011-{m:02d}-01") for m in range(8, 13)},
                  lead_start=day_of("2011-11-25"), event=day_of("2011-12-25")),
    )
    (OUT / "fig_example.json").write_text(json.dumps(out, indent=1))
    print(out["pattern"], "| purchases", len(t), "| global", round(out["global_support"], 4))
    for W, iv in dense.items():
        print(f"  W={W}:", [(str(data.date(a).date()), str(data.date(b).date())) for a, b in iv])
    print("  M1 months:", m1, "| M4 months of year:", m4)


if __name__ == "__main__":
    main()
