"""Baskets, item names and event calendars of each dataset.

A dataset is data/transactions_<name>.csv (Online Retail II: data/transactions.csv) with columns
Invoice, StockCode, InvoiceDate, plus data/items_<name>.csv mapping StockCode to Description.
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import numpy as np
import pandas as pd

DATA = Path(__file__).parent.parent / "data"

FILES = {
    "retail": "transactions.csv",
    "completejourney": "transactions_completejourney.csv",
    "cjtype": "transactions_cjtype.csv",
    "bakery": "transactions_bakery.csv",
    "sandwich": "transactions_sandwich.csv",
    "hm": "transactions_hm.csv",
    "hmtype": "transactions_hmtype.csv",
}

# Events and how many days before each one count as its lead-up window.
# Online Retail II sells mostly to gift shops that stock up ahead, so its lead-up is longer.
EVENTS = {
    "retail": (30, [
        ("Christmas", "2009-12-25"), ("Christmas", "2010-12-25"), ("Christmas", "2011-12-25"),
        ("Valentine's Day", "2010-02-14"), ("Valentine's Day", "2011-02-14"),
        ("Mother's Day (UK)", "2010-03-14"), ("Mother's Day (UK)", "2011-04-03"),
        ("Easter", "2010-04-04"), ("Easter", "2011-04-24"),
        ("Father's Day", "2010-06-20"), ("Father's Day", "2011-06-19"),
        ("Halloween", "2010-10-31"), ("Halloween", "2011-10-31"),
    ]),
    "bakery": (7, [
        ("Halloween", "2016-10-31"), ("Christmas", "2016-12-25"), ("New Year", "2017-01-01"),
        ("Valentine's Day", "2017-02-14"), ("Mother's Day (UK)", "2017-03-26"), ("Easter", "2017-04-16"),
    ]),
    "completejourney": (7, [
        ("New Year", "2017-01-01"), ("Super Bowl", "2017-02-05"), ("Valentine's Day", "2017-02-14"),
        ("Easter", "2017-04-16"), ("Mother's Day (US)", "2017-05-14"), ("Memorial Day", "2017-05-29"),
        ("Father's Day", "2017-06-18"), ("Independence Day", "2017-07-04"), ("Labor Day", "2017-09-04"),
        ("Halloween", "2017-10-31"), ("Thanksgiving", "2017-11-23"), ("Christmas", "2017-12-25"),
    ]),
    "cjtype": None,  # same calendar as completejourney, set below
    "hm": (14, [
        ("Christmas", "2018-12-25"), ("Christmas", "2019-12-25"), ("Valentine's Day", "2019-02-14"),
        ("Valentine's Day", "2020-02-14"), ("Black Friday", "2018-11-23"), ("Black Friday", "2019-11-29"),
        ("Midsummer", "2019-06-21"), ("Midsummer", "2020-06-19"),
        ("Easter", "2019-04-21"), ("Easter", "2020-04-12"),
    ]),
}




def us_events(first_year: int, last_year: int) -> list[tuple[str, str]]:
    """US holidays for every year in the range (same list as Complete Journey)."""
    from dateutil.easter import easter

    def nth(year, month, weekday, n):          # n-th given weekday of a month; n = -1 for the last
        days = pd.date_range(f"{year}-{month:02d}-01", periods=31)
        days = days[(days.month == month) & (days.weekday == weekday)]
        return days[n if n < 0 else n - 1]

    super_bowl = {2003: "01-26", 2004: "02-01", 2005: "02-06", 2006: "02-05", 2007: "02-04", 2008: "02-03",
                  2009: "02-01", 2010: "02-07", 2011: "02-06", 2012: "02-05", 2013: "02-03"}
    out = []
    for y in range(first_year, last_year + 1):
        out += [("New Year", f"{y}-01-01"), ("Valentine's Day", f"{y}-02-14"), ("Easter", str(easter(y))),
                ("Mother's Day (US)", str(nth(y, 5, 6, 2).date())), ("Memorial Day", str(nth(y, 5, 0, -1).date())),
                ("Father's Day", str(nth(y, 6, 6, 3).date())), ("Independence Day", f"{y}-07-04"),
                ("Labor Day", str(nth(y, 9, 0, 1).date())), ("Halloween", f"{y}-10-31"),
                ("Thanksgiving", str(nth(y, 11, 3, 4).date())), ("Christmas", f"{y}-12-25")]
        if y in super_bowl:
            out.append(("Super Bowl", f"{y}-{super_bowl[y]}"))
    return out


EVENTS["sandwich"] = (7, us_events(2003, 2013))
EVENTS["cjtype"] = EVENTS["completejourney"]
EVENTS["hmtype"] = EVENTS["hm"]


@dataclass
class Data:
    name: str
    baskets: list[np.ndarray]     # item ids per basket
    day: np.ndarray               # day index of each basket, 0 = day0
    day0: pd.Timestamp
    T: int                        # number of days
    codes: np.ndarray             # item id -> StockCode
    names: dict                   # StockCode -> Description
    invoices: np.ndarray          # basket index -> Invoice

    @property
    def tids(self) -> dict[int, np.ndarray]:
        """item id -> sorted basket indices."""
        rows = np.concatenate(self.baskets)
        cols = np.repeat(np.arange(len(self.baskets)), [len(b) for b in self.baskets])
        order = np.argsort(rows, kind="stable")
        rows, cols = rows[order], cols[order]
        cut = np.flatnonzero(np.diff(rows)) + 1
        return {int(r[0]): c for r, c in zip(np.split(rows, cut), np.split(cols, cut))}

    def date(self, d: int) -> pd.Timestamp:
        return self.day0 + pd.Timedelta(days=int(d))

    def label(self, pattern, width: int = 40) -> str:
        return " + ".join(str(self.names.get(self.codes[i], self.codes[i]))[:width].strip().title()
                          for i in pattern)

    def code(self, pattern) -> str:
        return "+".join(str(self.codes[i]) for i in pattern)

    def events(self):
        """(lead-up days, list of (event name, day index of the event))."""
        lead, evs = EVENTS[self.name]
        return lead, [(e, (pd.Timestamp(d) - self.day0).days) for e, d in evs]


def load(name: str) -> Data:
    path = DATA / FILES[name]
    if not path.exists():                      # the larger files are stored gzipped in the repository
        path = path.with_name(path.name + ".gz")
    df = pd.read_csv(path, dtype={"Invoice": str, "StockCode": str}, parse_dates=["InvoiceDate"])
    df = df.drop_duplicates(["Invoice", "StockCode"])
    if name == "retail":
        # Invoices without a customer (8%) average 72 items, and runs of 300+ item invoices make
        # every 4-subset of their items dense in quiet months (18.8M dense itemsets at W = 30).
        known = pd.read_csv(DATA / "customers_retail.csv", dtype=str).dropna(subset=["Customer"])
        df = df[df["Invoice"].isin(known["Invoice"])]
    inv_codes, invoices = pd.factorize(df["Invoice"], sort=True)
    item_codes, codes = pd.factorize(df["StockCode"], sort=True)
    inv_day = df.groupby(inv_codes)["InvoiceDate"].min().dt.normalize().sort_index()
    day0 = inv_day.min()
    day = (inv_day - day0).dt.days.to_numpy()
    order = np.lexsort((item_codes, inv_codes))
    cut = np.flatnonzero(np.diff(inv_codes[order])) + 1
    baskets = np.split(item_codes[order], cut)
    items_file = DATA / ("items_retail.csv" if name == "retail" else f"items_{name}.csv")
    names = pd.read_csv(items_file, dtype=str).set_index("StockCode")["Description"].to_dict()
    return Data(name, baskets, day, day0, int(day.max()) + 1, np.asarray(codes), names, np.asarray(invoices))


def customers(data: Data) -> np.ndarray | None:
    """Customer of each basket from data/customers_<name>.csv (Invoice, Customer), if the dataset has one."""
    f = DATA / f"customers_{data.name}.csv"
    if not f.exists():
        return None
    c = pd.read_csv(f, dtype=str).set_index("Invoice")["Customer"]
    return c.reindex(data.invoices).to_numpy()
