"""Checks the miners against the paper's example and against brute force on random data.

Usage: python analysis/test_mining.py
"""
from itertools import combinations

import numpy as np

from mining import apriori_window, calendar_patterns, fpgrowth, intervals, monthly, msapriori


def random_data(seed, n_baskets=300, n_items=12, T=60):
    rng = np.random.default_rng(seed)
    pop = rng.random(n_items) ** 2
    baskets, day = [], rng.integers(0, T, n_baskets)
    for d in day:
        # A burst: items 0-2 are much more popular in days 20..30.
        p = pop.copy()
        if 20 <= d < 30:
            p[:3] = 0.7
        b = np.flatnonzero(rng.random(n_items) < p)
        baskets.append(b)
    return baskets, day, T


def tidlists(baskets):
    t = {}
    for n, b in enumerate(baskets):
        for i in b:
            t.setdefault(int(i), []).append(n)
    return {i: np.array(v) for i, v in t.items()}


def all_itemsets(baskets, max_len):
    seen = set()
    for b in baskets:
        for k in range(1, min(len(b), max_len) + 1):
            seen.update(combinations(map(int, b), k))
    return seen


def test_paper_example():
    # Purchases of {a, b} at 1, 3, 7, 9, 20, 25, W = 10 with closed windows [l, l+10], sigma = 3:
    # the paper reports one dense interval [0, 13]. Closed windows of length 10 are 11 days here.
    day = np.array([1, 3, 7, 9, 20, 25])
    baskets = [np.array([0, 1])] * 6
    r = apriori_window(tidlists(baskets), day, T=26, W=11, thr=np.full(16, 3))
    assert r.intervals((0, 1)) == [(0, 13)], r.intervals((0, 1))


def test_fpgrowth(seed):
    baskets, _, _ = random_data(seed)
    got = fpgrowth(baskets, min_count=15, max_len=4)
    want = {}
    for p in all_itemsets(baskets, 4):
        c = sum(set(p) <= set(map(int, b)) for b in baskets)
        if c >= 15:
            want[p] = c
    assert got == want, (len(got), len(want))


def test_apriori_window(seed, W, rule):
    baskets, day, T = random_data(seed)
    n = np.bincount(day, minlength=T)
    tot = np.convolve(n, np.ones(W, int), "valid")
    thr = np.full(T - W + 1, 6) if rule == "count" else np.maximum(0.3 * tot, 3)
    got = apriori_window(tidlists(baskets), day, T, W, thr, max_len=4)
    want = {}
    for p in all_itemsets(baskets, 4):
        has = np.array([set(p) <= set(map(int, b)) for b in baskets])
        win = np.convolve(np.bincount(day[has], minlength=T), np.ones(W, int), "valid")
        s = win >= thr
        if s.any():
            want[p] = s
    assert set(got.starts) == set(want), (len(got.starts), len(want))
    for p, s in want.items():
        assert (got.starts[p] == s).all(), p
    return got.stats


def test_customers(seed, W):
    baskets, day, T = random_data(seed)
    cust = np.random.default_rng(seed + 100).integers(0, 8, len(baskets))
    thr = np.full(T - W + 1, 4)
    got = apriori_window(tidlists(baskets), day, T, W, thr, max_len=3, cust=cust, min_customers=4)
    want = {}
    for p in all_itemsets(baskets, 3):
        has = np.array([set(p) <= set(map(int, b)) for b in baskets])
        s = np.array([has[(day >= l) & (day < l + W)].sum() >= 4
                      and len(set(cust[has & (day >= l) & (day < l + W)])) >= 4 for l in range(T - W + 1)])
        if s.any():
            want[p] = s
    assert set(got.starts) == set(want) and all((got.starts[p] == s).all() for p, s in want.items())
    assert len(want) > 0


def test_msapriori(seed):
    baskets, _, _ = random_data(seed)
    n = len(baskets)
    got, mis = msapriori(tidlists(baskets), n, beta=0.4, ls=0.03, max_len=4)
    want = {}
    for p in all_itemsets(baskets, 4):
        c = sum(set(p) <= set(map(int, b)) for b in baskets)
        if c >= min(mis[i] for i in p):
            want[p] = c
    assert got == want, (len(got), len(want))


def test_monthly_and_calendar(seed):
    """M1 and M4 against brute force: 3 years of 12 'months' of 5 days each."""
    baskets, day, _ = random_data(seed, n_baskets=900, T=180)
    month = [(int(d) // 60, int(d) % 60 // 5 + 1) for d in day]
    m1 = monthly(baskets, month, rho=0.1, max_len=3)
    for m in set(month):
        bs = [b for b, mm in zip(baskets, month) if mm == m]
        need = -(-len(bs) // 10)          # ceil(0.1 * len)
        want = {p for p in all_itemsets(bs, 3) if sum(set(p) <= set(map(int, b)) for b in bs) >= need}
        assert m1[m] == want, m
    full = {m for m in m1 if m[0] < 2}    # pretend the third year is incomplete
    m4 = calendar_patterns(m1, full)
    for mo in range(1, 13):
        assert m4[mo] == m1[(0, mo)] & m1[(1, mo)]
    assert calendar_patterns(m1, {m for m in m1 if m[0] == 0}) == {}     # one year: no calendar pattern
    assert any(m4.values()) and any(m4[mo] != m1[(0, mo)] for mo in m4)  # the test is not vacuous


def test_intervals():
    s = np.array([0, 1, 1, 0, 0, 0, 0, 1, 0, 0], bool)    # T = 12 with W = 3
    assert intervals(s, 3) == [(1, 4), (7, 9)]


if __name__ == "__main__":
    test_paper_example()
    test_intervals()
    for seed in range(5):
        test_fpgrowth(seed)
        test_msapriori(seed)
        test_monthly_and_calendar(seed)
        for W in (1, 7, 15):
            test_customers(seed, W)
            for rule in ("count", "rate"):
                stats = test_apriori_window(seed, W, rule)
    print("all tests passed; last apriori-window stats:", stats)
