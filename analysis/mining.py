"""Itemset miners behind the five methods.

    fpgrowth        M0 (all baskets), M1 (one calendar month at a time), M4 (built on M1)
    apriori_window  M2, after Takahashi et al., arXiv:2604.24122
    msapriori       M3, after Liu, Hsu and Ma, KDD 1999

Patterns are sorted tuples of item ids. A basket is a sorted array of distinct item ids.
"""
from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass, field
from itertools import combinations
from math import ceil

import numpy as np
import scipy.sparse as sp


# ───────────────────────── FP-Growth ─────────────────────────

class _Node:
    __slots__ = ("item", "count", "parent", "children")

    def __init__(self, item, parent):
        self.item, self.count, self.parent, self.children = item, 0, parent, {}


def _build_tree(weighted_paths, min_count):
    """weighted_paths: iterable of (items, weight). Returns (header, order) or None if nothing is frequent."""
    counts = defaultdict(int)
    for items, w in weighted_paths:
        for i in items:
            counts[i] += w
    freq = {i: c for i, c in counts.items() if c >= min_count}
    if not freq:
        return None, None
    rank = {i: r for r, i in enumerate(sorted(freq, key=lambda i: (-freq[i], i)))}
    root, header = _Node(None, None), defaultdict(list)
    for items, w in weighted_paths:
        node = root
        for i in sorted((i for i in items if i in rank), key=rank.__getitem__):
            child = node.children.get(i)
            if child is None:
                child = node.children[i] = _Node(i, node)
                header[i].append(child)
            child.count += w
            node = child
    return header, freq


def fpgrowth(baskets, min_count: int, max_len: int | None = None) -> dict[tuple, int]:
    """All itemsets contained in at least min_count baskets (Han, Pei and Yin, 2000)."""
    out: dict[tuple, int] = {}

    def mine(paths, suffix):
        header, freq = _build_tree(paths, min_count)
        if header is None:
            return
        for item in sorted(freq, key=lambda i: (freq[i], i)):   # least frequent first
            pattern = tuple(sorted(suffix + (item,)))
            out[pattern] = freq[item]
            if max_len and len(pattern) >= max_len:
                continue
            base = []
            for node in header[item]:
                path, p = [], node.parent
                while p.item is not None:
                    path.append(p.item)
                    p = p.parent
                if path:
                    base.append((path, node.count))
            if base:
                mine(base, suffix + (item,))

    mine([(b, 1) for b in baskets], ())
    return out


def monthly(baskets, month, rho: float, max_len: int | None = None) -> dict:
    """M1: FP-Growth inside each calendar month, min_sup = rho of that month's baskets.

    month: one (year, month) label per basket. Returns label -> set of frequent itemsets.
    """
    by = defaultdict(list)
    for b, m in zip(baskets, month):
        by[m].append(b)
    return {m: set(fpgrowth(bs, ceil(rho * len(bs)), max_len)) for m, bs in sorted(by.items())}


def calendar_patterns(m1: dict, full_months) -> dict[int, set]:
    """M4: itemsets frequent in the same month of every year, for months with data in >= 2 years.

    m1: (year, month) -> frequent itemsets (from monthly); full_months: the (year, month) labels
    whose whole month lies inside the data. Returns month of year -> itemsets on pattern <*, month>.
    """
    out = {}
    for mo in range(1, 13):
        years = [m for m in full_months if m[1] == mo]
        if len(years) >= 2:
            out[mo] = set.intersection(*(m1[m] for m in years))
    return out


# ───────────────────────── Apriori-window ─────────────────────────

def window_sums(x: np.ndarray, W: int) -> np.ndarray:
    """Sum of x over days [l, l + W) for every start l = 0 .. T - W."""
    c = np.concatenate([[0], np.cumsum(x)])
    return c[W:] - c[:-W]


def covered(starts: np.ndarray, W: int) -> np.ndarray:
    """Days covered by at least one dense window, given the boolean dense starts."""
    T = len(starts) + W - 1
    d = np.zeros(T + 1, dtype=np.int64)
    idx = np.flatnonzero(starts)
    np.add.at(d, idx, 1)
    np.add.at(d, idx + W, -1)
    return np.cumsum(d)[:T] > 0


def intervals(starts: np.ndarray, W: int) -> list[tuple[int, int]]:
    """Dense intervals: maximal runs of days covered by dense windows, as inclusive (first, last) days."""
    cov = covered(starts, W).astype(np.int8)
    edges = np.flatnonzero(np.diff(np.concatenate([[0], cov, [0]])))
    return [(int(a), int(b) - 1) for a, b in zip(edges[::2], edges[1::2])]


@dataclass
class WindowResult:
    W: int
    starts: dict[tuple, np.ndarray]          # pattern -> boolean dense window starts
    support: dict[tuple, int]                # pattern -> baskets containing it, whole period
    stats: dict = field(default_factory=dict)

    def intervals(self, pattern):
        return intervals(self.starts[pattern], self.W)


def distinct_in_windows(cust: np.ndarray, day: np.ndarray, T: int, W: int) -> np.ndarray:
    """Number of distinct customers with a purchase in [l, l + W), for every start l.

    A purchase on day d puts its customer in the windows starting in [d - W + 1, d]; for each
    customer only the starts not already covered by their previous purchase are added.
    """
    L = T - W + 1
    order = np.lexsort((day, cust))
    c, d = cust[order], day[order]
    keep = np.ones(len(c), bool)
    keep[1:] = (c[1:] != c[:-1]) | (d[1:] != d[:-1])
    c, d = c[keep], d[keep]
    lo = d - W + 1
    same = np.zeros(len(c), bool)
    same[1:] = c[1:] == c[:-1]
    prev = np.where(same, np.concatenate([[0], d[:-1]]), -10 ** 9)
    lo = np.maximum(np.maximum(lo, prev + 1), 0)
    hi = np.minimum(d, L - 1)
    ok = lo <= hi
    diff = np.zeros(L + 1, dtype=np.int64)
    np.add.at(diff, lo[ok], 1)
    np.add.at(diff, hi[ok] + 1, -1)
    return np.cumsum(diff)[:L]


def apriori_window(tids: dict[int, np.ndarray], day: np.ndarray, T: int, W: int, thr: np.ndarray,
                   max_len: int | None = None, cust: np.ndarray | None = None,
                   min_customers: int = 1) -> WindowResult:
    """Every itemset with at least one dense window, with all of its dense windows.

    tids: item -> sorted basket indices; day: day index of each basket (0 .. T-1).
    A window [l, l + W) is dense for X when the baskets in it that contain X number >= thr[l]
    and, if cust (customer of each basket) is given, come from >= min_customers customers.
    thr has one entry per window start; a constant gives the count rule of the paper,
    rho * (baskets in the window) gives the local-support rule.

    Pruning is exact: both conditions hold for every subset of X whenever they hold for X,
    so X is only counted where all of its (k-1)-subsets are dense, and skipped if they share
    no dense window.
    """
    thr = np.asarray(thr, dtype=float)
    L = T - W + 1
    assert thr.shape == (L,)
    min_thr = thr.min()
    stats = {"candidates": 0, "pruned_subset": 0, "pruned_interval": 0, "counted": 0, "dense": 0}

    def dense(t, mask=None):
        win = window_sums(np.bincount(day[t], minlength=T), W)
        s = win >= thr
        if cust is not None and min_customers > 1 and s.any():
            s &= distinct_in_windows(cust[t], day[t], T, W) >= min_customers
        return s if mask is None else s & mask

    starts, support, level = {}, {}, {}
    for i, t in tids.items():
        if len(t) < min_thr:
            continue
        stats["counted"] += 1
        s = dense(t)
        if s.any():
            level[(i,)] = t
            starts[(i,)], support[(i,)] = s, len(t)
    k = 1
    while level and (max_len is None or k < max_len):
        k += 1
        nxt = {}
        if k == 2:
            cands = _pair_candidates(level, starts, min_thr, len(day))
        else:
            cands = _join(level)
        for a, b in cands:
            stats["candidates"] += 1
            pattern = a + b[-1:]
            if k > 2 and any(sub not in level for sub in combinations(pattern, k - 1)):
                stats["pruned_subset"] += 1
                continue
            mask = starts[a] & starts[b]
            if k > 2:
                for sub in combinations(pattern, k - 1):
                    mask &= starts[sub]
            if not mask.any():
                stats["pruned_interval"] += 1
                continue
            t = np.intersect1d(level[a], level[b], assume_unique=True)
            if len(t) < min_thr:
                stats["pruned_interval"] += 1
                continue
            stats["counted"] += 1
            s = dense(t, mask)
            if s.any():
                nxt[pattern] = t
                starts[pattern], support[pattern] = s, len(t)
        level = nxt
    stats["dense"] = len(starts)
    return WindowResult(W, starts, support, stats)


def _pair_candidates(level, starts, min_thr, n_baskets):
    """Pairs of dense items that co-occur at least min_thr times and share a dense window.

    Both conditions are necessary for the pair to be dense, so dropping the rest is exact; it
    only saves intersecting tid lists of pairs that can never be dense.
    """
    keys = sorted(level)
    ids = [k[0] for k in keys]
    rows = np.concatenate([level[k] for k in keys])
    cols = np.repeat(np.arange(len(keys)), [len(level[k]) for k in keys])
    B = sp.csr_matrix((np.ones(len(rows), dtype=np.int32), (rows, cols)), shape=(n_baskets, len(keys)))
    co = (B.T @ B).tocoo()
    S = np.stack([starts[k] for k in keys]).astype(np.float32)
    share = (S @ S.T) > 0
    keep = (co.row < co.col) & (co.data >= min_thr) & share[co.row, co.col]
    return sorted(((ids[i],), (ids[j],)) for i, j in zip(co.row[keep], co.col[keep]))


def _join(level):
    """Apriori join: two (k-1)-itemsets with the same first k-2 items."""
    groups = defaultdict(list)
    for p in sorted(level):
        groups[p[:-1]].append(p)
    for ps in groups.values():
        for x in range(len(ps)):
            for y in range(x + 1, len(ps)):
                yield ps[x], ps[y]


# ───────────────────────── MSApriori ─────────────────────────

def msapriori(tids: dict[int, np.ndarray], n_baskets: int, beta: float, ls: float,
              max_len: int | None = None) -> tuple[dict[tuple, int], dict[int, float]]:
    """Itemsets X with support(X) >= min over i in X of MIS(i), MIS(i) = max(beta * support(i), LS).

    Same output as MSApriori without the support-difference constraint. The search is seeded by
    the item of X with the lowest MIS, which makes the condition anti-monotone within each seed.
    Returns (pattern -> support count, item -> MIS as a count).
    """
    sup = {i: len(t) for i, t in tids.items()}
    mis = {i: max(beta * s, ls * n_baskets) for i, s in sup.items()}
    order = sorted(tids, key=lambda i: (mis[i], i))
    out: dict[tuple, int] = {}

    def grow(prefix, t, rest, need):
        for n, b in enumerate(rest):
            u = np.intersect1d(t, tids[b], assume_unique=True)
            if len(u) >= need:
                p = prefix + (b,)
                out[tuple(sorted(p))] = len(u)
                if max_len is None or len(p) < max_len:
                    grow(p, u, rest[n + 1:], need)

    for pos, a in enumerate(order):
        need = ceil(mis[a] - 1e-9)
        if sup[a] < need:
            continue
        out[(a,)] = sup[a]
        if max_len is None or max_len > 1:
            rest = [b for b in order[pos + 1:] if sup[b] >= need]
            grow((a,), tids[a], rest, need)
    return out, mis
