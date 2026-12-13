"""Run M0-M4 on one dataset and measure Q1 (hidden), Q2 (when, return), Q3 (scale) and the M1 check.

Usage:
    python analysis/run_experiments.py retail          # also: bakery, completejourney, hm
Outputs: analysis/out/<dataset>/summary.json plus one CSV per table, read by final-report.typ.

Density rule (all W): window [l, l+W) is dense for X when
    baskets with X >= max(rho * baskets in the window, sigma_min)
i.e. local support >= rho, the same rho as the global min_sup of M0. The paper's count rule
(a constant sigma) is run once at the main W for comparison.
Control: the same mining on data whose basket days are shuffled (traffic per day kept),
so anything dense there is dense by chance.
"""
from __future__ import annotations

import json
import sys
import time
from collections import Counter
from math import ceil
from pathlib import Path

import numpy as np
import pandas as pd

from datasets import customers, load
from mining import apriori_window, calendar_patterns, covered, fpgrowth, monthly, msapriori, window_sums

OUT = Path(__file__).parent / "out"

CONFIG = {
    "retail": dict(rho=0.02, sigma_min=10, kappa=5, Ws=(7, 30, 90), W=30, max_len=4, beta=0.25, ls=0.005,
                   shuffles=3, years=(2010, 2011)),
    "bakery": dict(rho=0.02, sigma_min=10, kappa=1, Ws=(7, 30), W=7, max_len=4, beta=0.25, ls=0.005,
                   shuffles=3, years=None),
    "completejourney": dict(rho=0.01, sigma_min=10, kappa=5, Ws=(7, 30, 90), W=30, max_len=4, beta=0.25, ls=0.0025,
                            shuffles=3, years=None),
    "cjtype": dict(rho=0.02, sigma_min=10, kappa=5, Ws=(7, 30, 90), W=30, max_len=4, beta=0.25, ls=0.005,
                   shuffles=3, years=None),
    # Three stores open 2003-2013; no customer ids, so no customer floor. Return compares 2011 and 2012.
    "sandwich": dict(rho=0.02, sigma_min=10, kappa=1, Ws=(7, 30, 90), W=30, max_len=4, beta=0.25, ls=0.005,
                     shuffles=3, years=(2011, 2012)),
    "hm": dict(rho=0.002, sigma_min=10, kappa=5, Ws=(7, 30, 90), W=30, max_len=3, beta=0.25, ls=0.0005,
               shuffles=1, years=None),
    # 50,000-customer sample, product-type level; years=None: compare the first two occurrences of each event
    "hmtype": dict(rho=0.02, sigma_min=10, kappa=5, Ws=(7, 30, 90), W=30, max_len=4, beta=0.25, ls=0.005,
                   shuffles=3, years=None),
}


def multi(patterns):
    return {p for p in patterns if len(p) > 1}


def covered_matrix(res, patterns):
    if not patterns:
        T = len(next(iter(res.starts.values()))) + res.W - 1 if res.starts else 0
        return np.zeros((0, T), bool)
    return np.stack([covered(res.starts[p], res.W) for p in patterns])


def run_m2(data, tids, day, W, cfg, cust, rule="rate"):
    n = np.bincount(day, minlength=data.T)
    tot = window_sums(n, W)
    if rule == "rate":
        thr = np.maximum(cfg["rho"] * tot, cfg["sigma_min"])
    else:
        thr = np.full(len(tot), max(cfg["rho"] * np.median(tot), cfg["sigma_min"]))
    t = time.time()
    res = apriori_window(tids, day, data.T, W, thr, cfg["max_len"], cust=cust, min_customers=cfg["kappa"])
    res.stats["seconds"] = round(time.time() - t, 2)
    return res


def event_days(data):
    """(lead, list of (event, occurrence year, boolean day mask of its lead-up window))."""
    lead, evs = data.events()
    out = []
    for e, d in evs:
        m = np.zeros(data.T, bool)
        a, b = max(d - lead, 0), min(d, data.T - 1)
        if a <= b:
            m[a:b + 1] = True
            out.append((e, data.date(d).year, m))
    return lead, out


def tie(cov, occ, base, min_lift=2.0):
    """Per pattern: the event whose lead-up windows hold the largest share of its dense days relative
    to that event's share of all days (lift), if the lift is at least min_lift; else None."""
    names = sorted({e for e, _, _ in occ})
    dense = cov.sum(1)
    lifts = []
    for e in names:
        m = np.any([mm for ee, _, mm in occ if ee == e], axis=0)
        lifts.append((cov[:, m].sum(1) / np.maximum(dense, 1)) / base[e])
    lifts = np.array(lifts)          # events x patterns
    best = lifts.argmax(0)
    return [names[b] if lifts[b, i] >= min_lift else None for i, b in enumerate(best)], lifts.max(0)


def analyse(name: str):
    cfg = CONFIG[name]
    data = load(name)
    tids = data.tids
    N, T = len(data.baskets), data.T
    out = OUT / name
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(0)
    dates = pd.DatetimeIndex([data.date(d) for d in range(T)])
    print(f"{name}: {N:,} baskets, {len(tids):,} items, {T} days")

    # ── M0, M1, M3, M4 ──
    m0 = fpgrowth(data.baskets, ceil(cfg["rho"] * N), cfg["max_len"])
    periods = pd.PeriodIndex([data.date(d) for d in data.day], freq="M")
    m1 = monthly(data.baskets, list(zip(periods.year, periods.month)), cfg["rho"], cfg["max_len"])
    full_months = {(p.year, p.month) for p in set(periods)
                   if p.start_time >= data.day0 and p.end_time.normalize() <= data.date(T - 1)}
    m3, _ = msapriori(tids, N, cfg["beta"], cfg["ls"], cfg["max_len"])
    m4 = calendar_patterns(m1, full_months)   # month of year -> patterns frequent there in every full year
    m1_all = set().union(*m1.values())
    m4_all = set().union(*m4.values()) if m4 else set()

    # ── M2, real and shuffled, every W ──
    cust = customers(data)
    cust_id = None if cust is None else pd.factorize(pd.Series(cust).fillna("?"))[0]
    m2, shuf = {}, {}
    for W in cfg["Ws"]:
        m2[W] = run_m2(data, tids, data.day, W, cfg, cust_id)
        shuf[W] = [run_m2(data, tids, rng.permutation(data.day), W, cfg, cust_id) for _ in range(cfg["shuffles"])]
        print(f"  W={W}: {m2[W].stats}")
    W0 = cfg["W"]
    count_rule = run_m2(data, tids, data.day, W0, cfg, cust_id, rule="count")

    # ── Q1 hidden ──
    q1 = []
    for W in cfg["Ws"]:
        real = multi(m2[W].starts)
        hidden = real - set(m0)
        sh = [multi(s.starts) for s in shuf[W]]
        sh_hidden = np.mean([len(s - set(m0)) for s in sh])
        q1.append(dict(W=W, dense=len(real), in_m0=len(real & set(m0)), hidden=len(hidden),
                       hidden_ratio=len(hidden) / max(len(real), 1),
                       shuffled_dense=float(np.mean([len(s) for s in sh])), shuffled_hidden=float(sh_hidden),
                       beyond_chance=1 - sh_hidden / max(len(hidden), 1)))
    pd.DataFrame(q1).to_csv(out / "q1.csv", index=False)

    hidden0 = sorted(multi(m2[W0].starts) - set(m0))
    methods = [
        dict(method="M0", itemsets=len(multi(m0)), hidden_found=0, time="none"),
        dict(method="M1", itemsets=len(multi(m1_all)), hidden_found=len(set(hidden0) & m1_all), time="month"),
        dict(method="M2", itemsets=len(multi(m2[W0].starts)), hidden_found=len(hidden0), time="interval"),
        dict(method="M3", itemsets=len(multi(m3)), hidden_found=len(set(hidden0) & set(m3)), time="none"),
        dict(method="M4", itemsets=len(multi(m4_all)), hidden_found=len(set(hidden0) & m4_all),
             time="month, every year" if m4 else "n/a (< 2 years)"),
    ]
    # Hidden patterns no other method returns (M0 returns none by definition; M4 is a subset of M1).
    only_m2 = set(hidden0) - m1_all - set(m3) - m4_all
    methods.append(dict(method="Only M2", itemsets=len(only_m2), hidden_found=len(only_m2), time="interval"))
    for r in methods:
        r["hidden_share"] = r["hidden_found"] / max(len(hidden0), 1)
    pd.DataFrame(methods).to_csv(out / "methods.csv", index=False)

    # ── Q2 when ──
    lead, occ = event_days(data)
    names = sorted({e for e, _, _ in occ})
    base = {e: np.any([m for ee, _, m in occ if ee == e], axis=0).mean() for e in names}
    any_event = np.any([m for _, _, m in occ], axis=0)

    def q2_for(res, patterns):
        cov = covered_matrix(res, patterns)
        tied, lift = tie(cov, occ, base)
        r_event = cov[:, any_event].sum(1) / np.maximum(cov.sum(1), 1)
        return cov, tied, lift, r_event

    cov0, tied0, lift0, r0 = q2_for(m2[W0], hidden0)
    sh_tied = []
    for s in shuf[W0]:
        hs = sorted(multi(s.starts) - set(m0))
        sh_tied.append(Counter(q2_for(s, hs)[1]) if hs else Counter())
    q2 = []
    cnt = Counter(tied0)
    n_sh = np.mean([sum(c.values()) for c in sh_tied])
    for e in names + [None]:
        sh_e = float(np.mean([c[e] for c in sh_tied]))
        share = cnt[e] / max(len(hidden0), 1)
        q2.append(dict(event=e or "no event", base=base[e] if e else None, tied=cnt[e], tied_share=share,
                       shuffled_tied=sh_e, shuffled_share=sh_e / max(n_sh, 1),
                       enrichment=share / (sh_e / n_sh) if sh_e else None))
    pd.DataFrame(q2).to_csv(out / "q2.csv", index=False)

    # ── Q2 return: dense before the same event in both years ──
    # Years given: that event in those two calendar years. Otherwise: its first two occurrences.
    ret = []
    for e in names:
        ms = [(y, m) for ee, y, m in occ if ee == e and (not cfg["years"] or y in cfg["years"])]
        if len(ms) < 2:
            continue
        (y1, m1_), (y2, m2_) = ms[:2]
        idx = [i for i, t in enumerate(tied0) if t == e]
        both = sum(cov0[i, m1_].any() and cov0[i, m2_].any() for i in idx)
        ret.append(dict(event=e, years=f"{y1}/{y2}", tied=len(idx), both_years=both, share=both / max(len(idx), 1)))
    pd.DataFrame(ret, columns=["event", "years", "tied", "both_years", "share"]).to_csv(out / "return.csv", index=False)

    # ── Q3 scale and the M1 check ──
    q3 = []
    for W in cfg["Ws"]:
        hid = sorted(multi(m2[W].starts) - set(m0))
        ivs = [iv for p in hid for iv in m2[W].intervals(p)]
        lengths = np.array([b - a + 1 for a, b in ivs]) if ivs else np.array([0])
        touch = [sum(m[a:b + 1].any() for _, _, m in occ) for a, b in ivs]
        cross = [dates[a].to_period("M") != dates[b].to_period("M") for a, b in ivs]
        tied = q2_for(m2[W], hid)[1] if hid else []
        q3.append(dict(W=W, hidden=len(hid), intervals_per_pattern=len(ivs) / max(len(hid), 1),
                       mean_len=float(lengths.mean()), median_len=float(np.median(lengths)),
                       at_most_one_event=float(np.mean([t <= 1 for t in touch])) if ivs else None,
                       tied_share=float(np.mean([t is not None for t in tied])) if hid else None,
                       cross_month=float(np.mean(cross)) if ivs else None,
                       missed_by_m1=float(np.mean([p not in m1_all for p in hid])) if hid else None,
                       seconds=m2[W].stats["seconds"],
                       counted=m2[W].stats["counted"], pruned_interval=m2[W].stats["pruned_interval"],
                       pruned_subset=m2[W].stats["pruned_subset"]))
    pd.DataFrame(q3).to_csv(out / "q3.csv", index=False)

    # ── count rule (paper) vs local-support rule, main W ──
    busy = window_sums(np.bincount(data.day, minlength=T), 1)       # baskets per day
    smooth = np.convolve(busy, np.ones(W0) / W0, "same")
    top = smooth >= np.quantile(smooth, 0.8)
    rules = []
    for rule, res in (("count (paper)", count_rule), ("local support (ours)", m2[W0])):
        ps = sorted(multi(res.starts))
        cov = covered_matrix(res, ps)
        rules.append(dict(rule=rule, dense=len(ps), threshold=res.stats.get("thr", None),
                          busiest_share=float(cov[:, top].sum() / max(cov.sum(), 1))))
    pd.DataFrame(rules).to_csv(out / "rules.csv", index=False)

    # ── every hidden pattern at the main W: support, rise, interval, customers ──
    n_day = np.bincount(data.day, minlength=T)
    tot = window_sums(n_day, W0)
    tied_of = dict(zip(hidden0, tied0))
    rows, tp_of = [], {}
    first = {i: data.day[t].min() for i, t in tids.items()}
    last = {i: data.day[t].max() for i, t in tids.items()}
    cum = np.concatenate([[0], np.cumsum(n_day)])
    for p in hidden0:
        tp = tids[p[0]]
        for i in p[1:]:
            tp = np.intersect1d(tp, tids[i], assume_unique=True)
        tp_of[p] = tp
        win = window_sums(np.bincount(data.day[tp], minlength=T), W0)
        local = np.where(tot > 0, win / np.maximum(tot, 1), 0)
        ivs = m2[W0].intervals(p)
        a, b = max(ivs, key=lambda iv: iv[1] - iv[0])
        cov = covered(m2[W0].starts[p], W0)
        in_d = tp[cov[data.day[tp]]]
        row = dict(pattern=data.label(p), codes=data.code(p), size=len(p), global_support=len(tp) / N,
                   peak_support=local.max(), rise=local.max() / (len(tp) / N), intervals=len(ivs),
                   first=str(dates[ivs[0][0]].date()), longest=f"{dates[a]:%Y-%m-%d} .. {dates[b]:%Y-%m-%d}",
                   dense_days=int(cov.sum()), event=tied_of[p] or "no event", baskets_dense=len(in_d),
                   # support while every item of p is on sale (first to last sale of each item)
                   life_support=len(tp) / max(cum[min(last[i] for i in p) + 1] - cum[max(first[i] for i in p)], 1))
        if cust is not None:
            c = pd.Series(cust[in_d]).dropna()
            row["customers_dense"] = c.nunique()
            row["top_customer_share"] = c.value_counts(normalize=True).iloc[0] if len(c) else 1.0
        rows.append(row)
    hid = pd.DataFrame(rows)
    hid.to_csv(out / "hidden.csv", index=False)

    # Cases: largest rise over global support, bought by many customers, no two sharing 2+ items.
    # Patterns frequent while their items are on sale are product-lifecycle effects, not timing.
    pool = hid[hid["life_support"] < cfg["rho"]].sort_values("rise", ascending=False)
    if cust is not None:
        pool = pool[(pool["customers_dense"] >= 10) & (pool["top_customer_share"] <= 0.5)]
    cases, chosen = [], []
    for _, r in pool.iterrows():
        p = hidden0[r.name]
        if any(len(set(p) & set(q)) >= 2 or set(p) <= set(q) or set(q) <= set(p) for q in chosen):
            continue
        chosen.append(p)
        cases.append(r)
        if len(cases) == 8:
            break
    pd.DataFrame(cases).to_csv(out / "cases.csv", index=False)

    # Weekly local support of the top three cases, for the report's timeline figure.
    weeks = pd.Series(dates).dt.to_period("W")
    wk_tot = pd.Series(n_day).groupby(weeks.values).sum()
    series = {"week": [str(w.start_time.date()) for w in wk_tot.index]}
    for k, p in enumerate(chosen):
        cnt_p = pd.Series(np.bincount(data.day[tp_of[p]], minlength=T)).groupby(weeks.values).sum()
        series[f"case{k + 1}"] = (cnt_p / wk_tot.replace(0, np.nan)).fillna(0).round(4).tolist()
    pd.DataFrame(series).to_csv(out / "weekly_cases.csv", index=False)

    # Hidden patterns dense in each calendar month: real vs shuffled.
    month_idx = dates.to_period("M")
    months = sorted(set(month_idx))

    def per_month(res, patterns):
        cov = covered_matrix(res, patterns)
        return [int(cov[:, month_idx == m].any(1).sum()) for m in months]

    real_m = per_month(m2[W0], hidden0)
    sh_m = np.mean([per_month(s, sorted(multi(s.starts) - set(m0))) for s in shuf[W0]], axis=0)
    pd.DataFrame(dict(month=[str(m) for m in months], real=real_m, shuffled=sh_m.round(1))).to_csv(
        out / "monthly.csv", index=False)

    # Ablations and checks at the main W.
    extra = {}
    if cust is not None:
        # Without the customer condition: how many hidden patterns, and how many are one customer's.
        no_k = run_m2(data, tids, data.day, W0, dict(cfg, kappa=1), cust_id)
        hid1 = sorted(multi(no_k.starts) - set(m0))
        maj = []
        for p in hid1:
            tp = tids[p[0]]
            for i in p[1:]:
                tp = np.intersect1d(tp, tids[i], assume_unique=True)
            in_d = tp[covered(no_k.starts[p], W0)[data.day[tp]]]
            maj.append(pd.Series(cust_id[in_d]).value_counts(normalize=True).iloc[0] > 0.5)
        extra["no_kappa"] = dict(hidden=len(hid1), one_customer_majority=float(np.mean(maj)))
    # Product lifecycle: is the pattern frequent while all of its items are on sale?
    extra["frequent_within_lifetime"] = float((hid["life_support"] >= cfg["rho"]).mean()) if len(hid) else None
    # Where in the year the dense days of named product groups fall (Online Retail II).
    if name == "retail":
        groups = {"Christmas items": "Christmas|Xmas|Advent",
                  "Heart / love items": "(?=.*(Love|Heart))(?!.*Christmas)",
                  "All hidden": "."}
        rows = []
        for g, rx in groups.items():
            sel = hid["pattern"].str.contains(rx, case=False, regex=True)
            cnt = np.zeros(12)
            for p in (hidden0[i] for i in np.flatnonzero(sel)):
                cnt += np.bincount(dates[covered(m2[W0].starts[p], W0)].month - 1, minlength=12)
            rows.append(dict(group=g, patterns=int(sel.sum()), **{f"m{k + 1}": round(cnt[k] / cnt.sum(), 3)
                                                                   for k in range(12)}))
        pd.DataFrame(rows).to_csv(out / "named_months.csv", index=False)

    conc = None
    if cust is not None:
        conc = dict(median_top_customer_share=float(hid["top_customer_share"].median()),
                    share_patterns_one_customer_majority=float((hid["top_customer_share"] > 0.5).mean()))

    summary = dict(
        dataset=name, config={k: v for k, v in cfg.items()}, baskets=N, items=len(tids), days=T,
        first=str(data.day0.date()), last=str(data.date(T - 1).date()),
        mean_basket=float(np.mean([len(b) for b in data.baskets])), lead=lead, events=len(occ),
        m0=len(multi(m0)), m0_items=len(m0) - len(multi(m0)), any_event_base=float(any_event.mean()),
        hidden_r_event_mean=float(r0.mean()) if len(r0) else None,
        hidden_above_base=float((r0 > any_event.mean()).mean()) if len(r0) else None,
        m0_in_m2=len(multi(m0) & set(m2[W0].starts)) / max(len(multi(m0)), 1),
        concentration=conc, **extra,
    )
    (out / "summary.json").write_text(json.dumps(summary, indent=2, default=str))
    for f in ("q1", "methods", "q2", "return", "q3", "rules", "cases", "monthly") + (("named_months",) if name == "retail" else ()):
        print(f"── {f}\n{pd.read_csv(out / f'{f}.csv').to_string(index=False)}")
    print(json.dumps(summary, indent=2, default=str))


if __name__ == "__main__":
    analyse(sys.argv[1])
