"""Page 9 extensions 1-3, from the results already in analysis/out/ (no re-mining, no data/ needed).

Usage (from the repo root):  python analysis/overview_extension.py
Writes analysis/out/overview/{bursts.csv, items.csv, categories.csv}.

1. Real bursts vs threshold-edge patterns: rise = peak local support / global support.
   A hidden pattern is a "burst" when rise >= RISE_MIN, and "near threshold" when its global
   support is already >= NEAR * rho (it only wobbles across rho).
2. Seasonality vs what only M2 finds: median rise next to Only-M2 / M1 / M3 / M4 shares.
3. What the hidden patterns are made of: most frequent items, and keyword categories.
"""
from collections import Counter
from pathlib import Path

import pandas as pd

OUT = Path(__file__).parent / "out"
DATASETS = {"retail": "Online Retail II", "cjtype": "Complete Journey", "bakery": "Bread Basket", "hmtype": "H&M", "sandwich": "Sandwich Analytics"}
RHO = 0.02          # rho of all four configs in run_experiments.CONFIG
RISE_MIN = 2.0      # "real burst": at its peak at least twice its global support
NEAR = 0.75         # "near threshold": global support >= 0.75 * rho (1.5%)
# Keyword groups per dataset (regex on the pattern label, case-insensitive). Edit freely.
CATEGORIES = {
    "retail": {"Christmas": "christmas|xmas|advent", "Heart / love": "heart|love", "Lunch bag": "lunch bag",
               "Hot water bottle": "hot water", "Bunting / party": "bunting|party", "Baking": "cake|baking|cookie"},
    "hmtype": {"Swimwear": "swim|bikini", "Summer tops/shorts": "shorts|vest top", "Dress": "dress",
               "Knitwear": "sweater|cardigan", "Underwear": "underwear|bra|briefs"},
    "cjtype": {"Milk": "milk", "Bread / buns": "bread|buns|rolls", "Fruit": "fruit|berries|bananas"},
    "sandwich": {"Chips": "chips", "Drink": "drink", "Bacon add-on": "bacon"},
    "bakery": {"Coffee / tea": "coffee|tea", "Bread": "bread", "Cake / pastry": "cake|brownie|pie|medialuna"},
}


def main():
    dest = OUT / "overview"
    dest.mkdir(parents=True, exist_ok=True)
    rows, items, cats = [], [], []
    for d, label in DATASETS.items():
        h = pd.read_csv(OUT / d / "hidden.csv")
        m = pd.read_csv(OUT / d / "methods.csv").set_index("method")["hidden_share"]
        W = int(pd.read_json(OUT / d / "summary.json", typ="series")["config"]["W"])
        q1 = pd.read_csv(OUT / d / "q1.csv").set_index("W").loc[W]
        burst = h["rise"] >= RISE_MIN
        rows.append(dict(dataset=label, W=W, hidden=len(h), beyond_chance=round(q1["beyond_chance"], 3),
                         rise_median=round(h["rise"].median(), 2), rise_p90=round(h["rise"].quantile(0.9), 2),
                         near_threshold=round((h["global_support"] >= NEAR * RHO).mean(), 3),
                         bursts=int(burst.sum()), burst_share=round(burst.mean(), 3),
                         **{k: round(m[k], 3) for k in ("M1", "M3", "M4", "Only M2")}))
        c = Counter(i.strip() for p in h["pattern"] for i in p.split(" + "))
        for item, n in c.most_common(10):
            items.append(dict(dataset=label, item=item, hidden_patterns=n, share=round(n / len(h), 3)))
        for g, rx in CATEGORIES.get(d, {}).items():
            sel = h["pattern"].str.contains(rx, case=False, regex=True)
            cats.append(dict(dataset=label, category=g, hidden_patterns=int(sel.sum()), share=round(sel.mean(), 3),
                             rise_median=round(h.loc[sel, "rise"].median(), 2) if sel.any() else None,
                             top_event=h.loc[sel, "event"].mode().iat[0] if sel.any() else None))
    for name, df in (("bursts", rows), ("items", items), ("categories", cats)):
        df = pd.DataFrame(df)
        df.to_csv(dest / f"{name}.csv", index=False)
        print(f"── {name}\n{df.to_string(index=False)}\n")


if __name__ == "__main__":
    main()
