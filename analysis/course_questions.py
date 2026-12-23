"""Two questions asked in class, answered from the data.

    python analysis/course_questions.py flat    # how flat is item demand in each dataset
    python analysis/course_questions.py cj      # Complete Journey: discounts in dense intervals (needs R + data/raw)
    python analysis/course_questions.py hm      # H&M: spring 2020 (lockdown) against spring 2019 (needs data/raw/hm)
Output: analysis/out/course/

Q1  Why does Complete Journey have so few hidden patterns, and do the patterns show the store's discounts?
    flat  peak / global: an item's largest local support in a W-day window over its global support.
          A pattern below rho overall can only be hidden if its local support climbs above rho somewhere.
    cj    discount rate of an item = share of its sold lines with a shelf discount (retail_disc > 0).
          For every hidden pattern: its items' discount rate on its dense days minus on the other days.
          Null: the dense days are shifted in a circle by a random number of days (keeps their length).
Q2  H&M: what changed in spring 2020?
    hm    share of baskets with a product type (or a pair), 15 Mar - 31 May 2020 against the same dates
          in 2019, divided by the same ratio for 1 Jan - 14 Mar (the weeks before the lockdown), so that
          a change that was already there in winter is not counted.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import pandas as pd

from datasets import customers, load
from mining import covered, window_sums
from run_experiments import CONFIG, multi, run_m2

ROOT = Path(__file__).parent
OUT = ROOT / "out" / "course"
RAW = ROOT.parent / "data" / "raw"


def cust_ids(data):
    c = customers(data)
    return None if c is None else pd.factorize(pd.Series(c).fillna("?"))[0]


def item_daily(data):
    T, n_items = data.T, len(data.codes)
    idx = np.concatenate(data.baskets).astype(np.int64) * T + np.repeat(data.day, [len(b) for b in data.baskets])
    return np.bincount(idx, minlength=n_items * T).reshape(n_items, T)


def flat():
    rows = []
    for name in ("retail", "cjtype", "bakery", "hmtype", "sandwich"):
        data, W = load(name), CONFIG[name]["W"]
        N, D = len(data.baskets), item_daily(data)
        tot = window_sums(np.bincount(data.day, minlength=data.T), W)
        glob = D.sum(1) / N
        keep = glob >= 0.005
        cs = np.concatenate([np.zeros((keep.sum(), 1), np.int64), np.cumsum(D[keep], 1)], 1)
        local = (cs[:, W:] - cs[:, :-W]) / np.maximum(tot, 1)
        ratio = local.max(1) / glob[keep]
        rows.append(dict(dataset=name, W=W, items=int(keep.sum()), peak_over_global_median=np.median(ratio),
                         share_peak_ge_2=(ratio >= 2).mean(), mean_basket=np.mean([len(b) for b in data.baskets]),
                         days=data.T))
    save("flat", pd.DataFrame(rows))


def cj_lines(data):
    """One row per sold line of Complete Journey: basket index, item id (product type), discount fields."""
    with tempfile.TemporaryDirectory() as tmp:
        r = f"""
        t <- readRDS("{RAW / 'completejourney' / 'transactions.rds'}")
        write.csv(t[, c("basket_id", "product_id", "quantity", "sales_value", "retail_disc", "coupon_disc")],
                  "{tmp}/tx.csv", row.names = FALSE)
        load("{RAW / 'completejourney' / 'products.rda'}")
        write.csv(products[, c("product_id", "product_type")], "{tmp}/products.csv", row.names = FALSE)
        """
        subprocess.run(["Rscript", "-e", r], check=True)
        tx = pd.read_csv(f"{tmp}/tx.csv", dtype={"basket_id": str, "product_id": str})
        pr = pd.read_csv(f"{tmp}/products.csv", dtype=str).dropna()
    tx = tx[tx["quantity"] > 0].merge(pr, on="product_id")
    tx["b"] = pd.Series(np.arange(len(data.invoices)), index=data.invoices).reindex(tx["basket_id"]).to_numpy()
    tx["i"] = pd.Series(np.arange(len(data.codes)), index=data.codes).reindex(tx["product_type"]).to_numpy()
    tx = tx.dropna(subset=["b", "i"]).astype({"b": int, "i": int})
    tx["day"] = data.day[tx["b"]]
    return tx


def cj():
    name = "cjtype"
    cfg, data = CONFIG[name], load(name)
    T, N, n_items = data.T, len(data.baskets), len(data.codes)
    tx = cj_lines(data)
    tx["disc"] = tx["retail_disc"] > 0
    key = tx["i"].to_numpy() * T + tx["day"].to_numpy()
    L = np.bincount(key, minlength=n_items * T).reshape(n_items, T).astype(float)
    Dn = np.bincount(key, weights=tx["disc"], minlength=n_items * T).reshape(n_items, T)
    depth = tx["retail_disc"].sum() / (tx["sales_value"].sum() + tx["retail_disc"].sum())
    rows = [dict(key="all", what="all lines", n=len(tx), discounted_share=tx["disc"].mean(), depth=depth,
                 coupon_share=(tx["coupon_disc"] > 0).mean())]

    # weekly: does an item sell in more baskets in the weeks it is discounted more?
    D = item_daily(data)
    wk = np.arange(T) // 7
    keep = np.flatnonzero(D.sum(1) / N >= 0.01)
    n_wk = np.bincount(wk, weights=np.bincount(data.day, minlength=T))
    cor = []
    for i in keep:
        share = np.bincount(wk, weights=D[i]) / n_wk
        rate = np.bincount(wk, weights=Dn[i]) / np.maximum(np.bincount(wk, weights=L[i]), 1)
        cor.append(pd.Series(share).corr(pd.Series(rate), method="spearman"))
    cor = np.array(cor)
    rows.append(dict(key="weekly", what="items with support >= 1%: weekly basket share vs weekly discount rate (Spearman)",
                     n=len(keep), median=np.nanmedian(cor), share_above_0_3=(cor > 0.3).mean()))

    rng = np.random.default_rng(0)
    tids, cust = data.tids, cust_ids(data)
    from mining import fpgrowth
    from math import ceil
    m0 = set(fpgrowth(data.baskets, ceil(cfg["rho"] * N), cfg["max_len"]))
    detail = []
    for W in (7, 30):
        res = run_m2(data, tids, data.day, W, cfg, cust)
        hidden = sorted(multi(res.starts) - m0)
        diffs, null = [], []
        for p in hidden:
            cov = covered(res.starts[p], W)
            items = list(p)

            def diff(c):
                out = []
                for i in items:
                    a, b = L[i, c].sum(), L[i, ~c].sum()
                    if a == 0 or b == 0:
                        return np.nan
                    out.append(Dn[i, c].sum() / a - Dn[i, ~c].sum() / b)
                return float(np.mean(out))
            d = diff(cov)
            diffs.append(d)
            null.append([diff(np.roll(cov, s)) for s in rng.integers(1, T, 200)])
            detail.append(dict(W=W, pattern=data.label(p), dense_days=int(cov.sum()),
                               rate_dense=float(np.mean([Dn[i, cov].sum() / max(L[i, cov].sum(), 1) for i in items])),
                               rate_other=float(np.mean([Dn[i, ~cov].sum() / max(L[i, ~cov].sum(), 1) for i in items])),
                               diff=d))
        diffs, null = np.array(diffs), np.array(null)
        ok = ~np.isnan(diffs)
        med_null = np.nanmedian(null[ok], 0)
        rows.append(dict(key=f"W{W}", what=f"hidden patterns W={W}: discount rate on dense days minus other days", n=int(ok.sum()),
                         median=np.median(diffs[ok]), share_positive=(diffs[ok] > 0).mean(),
                         null_median=float(np.median(med_null)),
                         p_value=float((1 + (med_null >= np.median(diffs[ok])).sum()) / (1 + len(med_null))),
                         share_diff_ge_5pt=(diffs[ok] >= 0.05).mean()))
    save("cj_discount", pd.DataFrame(rows))
    save("cj_discount_patterns", pd.DataFrame(detail).sort_values(["W", "diff"], ascending=[True, False]), show=25)


def hm():
    name = "hmtype"
    cfg, data = CONFIG[name], load(name)
    T, N = data.T, len(data.baskets)
    dates = pd.DatetimeIndex([data.date(d) for d in range(T)])

    def days(a, b):
        return (dates >= a) & (dates <= b)
    lock20, lock19 = days("2020-03-15", "2020-05-31"), days("2019-03-15", "2019-05-31")
    pre20, pre19 = days("2020-01-01", "2020-03-14"), days("2019-01-01", "2019-03-14")
    n_day = np.bincount(data.day, minlength=T).astype(float)

    def did(daily):
        """(share in lockdown 2020 / same dates 2019) / (same ratio for the weeks before)."""
        s = {k: daily[..., m].sum(-1) / n_day[m].sum() for k, m in
             dict(l20=lock20, l19=lock19, p20=pre20, p19=pre19).items()}
        with np.errstate(divide="ignore", invalid="ignore"):
            return s, (s["l20"] / s["l19"]) / (s["p20"] / s["p19"])

    D = item_daily(data).astype(float)
    size = np.array([len(x) for x in data.baskets], float)
    per_day = np.bincount(data.day, weights=size, minlength=T)
    save("hm_baskets", pd.DataFrame([dict(period=k, baskets=int(n_day[m].sum()), types_per_basket=per_day[m].sum() / n_day[m].sum())
                                     for k, m in (("spring 2019", lock19), ("spring 2020", lock20),
                                                  ("winter 2019", pre19), ("winter 2020", pre20))]))
    s, r = did(D)
    it = pd.DataFrame(dict(item=[data.names.get(c, c) for c in data.codes], spring19=s["l19"], spring20=s["l20"],
                           winter19=s["p19"], winter20=s["p20"], yoy_spring=s["l20"] / s["l19"], did=r))
    it = it[(it[["spring19", "spring20"]].max(1) >= 0.01) & (it[["winter19", "winter20"]].min(1) >= 0.002)]
    save("hm_items", it.sort_values("did", ascending=False), show=60)

    tids, cust = data.tids, cust_ids(data)
    res = run_m2(data, tids, data.day, cfg["W"], cfg, cust)
    rows = []
    for p in sorted(multi(res.starts)):
        tp = tids[p[0]]
        for i in p[1:]:
            tp = np.intersect1d(tp, tids[i], assume_unique=True)
        daily = np.bincount(data.day[tp], minlength=T).astype(float)
        s, r = did(daily)
        cov = covered(res.starts[p], cfg["W"])
        rows.append(dict(pattern=data.label(p), global_support=len(tp) / N, spring19=s["l19"], spring20=s["l20"],
                         yoy_spring=s["l20"] / s["l19"], did=r, dense_days_spring19=int(cov[lock19].sum()),
                         dense_days_spring20=int(cov[lock20].sum())))
    pat = pd.DataFrame(rows)
    pat["dense"] = np.select([(pat.dense_days_spring19 > 0) & (pat.dense_days_spring20 > 0),
                              pat.dense_days_spring19 > 0, pat.dense_days_spring20 > 0],
                             ["both", "only 2019", "only 2020"], "neither")
    save("hm_patterns", pat.sort_values("did", ascending=False), show=80)
    print(pat["dense"].value_counts().to_string())

    # All customers (not the sample): sold lines per channel. 1 = store, 2 = online.
    raw = pd.read_csv(RAW / "hm" / "transactions_train.csv", usecols=["t_dat", "sales_channel_id"])
    raw["t_dat"] = pd.to_datetime(raw["t_dat"])
    ch = raw.groupby(["t_dat", "sales_channel_id"]).size().unstack(fill_value=0)
    out = []
    for label, a, b in (("spring 2019", "2019-03-15", "2019-05-31"), ("spring 2020", "2020-03-15", "2020-05-31"),
                        ("winter 2019", "2019-01-01", "2019-03-14"), ("winter 2020", "2020-01-01", "2020-03-14"),
                        ("first 4 weeks of lockdown", "2020-03-15", "2020-04-11"),
                        ("same 4 weeks 2019", "2019-03-15", "2019-04-11")):
        x = ch.loc[a:b].sum()
        out.append(dict(period=label, lines=int(x.sum()), store=int(x[1]), online=int(x[2]), online_share=x[2] / x.sum()))
    save("hm_channel", pd.DataFrame(out))
    wk = ch.resample("W").sum()
    wk["online_share"] = wk[2] / wk.sum(1)
    save("hm_channel_weekly", wk.reset_index().rename(columns={1: "store", 2: "online"}), show=0)


def save(name, df, show=40):
    OUT.mkdir(parents=True, exist_ok=True)
    df.to_csv(OUT / f"{name}.csv", index=False)
    if show:
        with pd.option_context("display.width", 250, "display.max_columns", 30, "display.max_colwidth", 70):
            print(f"── {name}\n{df.head(show).round(4).to_string(index=False)}\n")


if __name__ == "__main__":
    {"flat": flat, "cj": cj, "hm": hm}[sys.argv[1]]()
