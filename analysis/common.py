"""Shared loader: read UCI Online Retail II once, cache the cleaned rows as CSV."""
from pathlib import Path

import pandas as pd

CACHE = Path(__file__).parent.parent / "data" / "transactions.csv"


def load(path: str | None = None) -> pd.DataFrame:
    """Return product rows of non-cancelled invoices: Invoice, StockCode, InvoiceDate.

    Reading the xlsx takes minutes, so the cleaned rows are cached in data/transactions.csv.
    """
    if CACHE.exists():
        return pd.read_csv(CACHE, dtype={"Invoice": str, "StockCode": str}, parse_dates=["InvoiceDate"])
    if path is None:
        raise SystemExit(f"{CACHE} not found: pass the path to online_retail_II.xlsx once to build it")
    sheets = pd.read_excel(path, sheet_name=None, dtype={"Invoice": str, "StockCode": str})
    df = pd.concat(sheets.values(), ignore_index=True).drop_duplicates()
    n_raw = len(df)
    df = df[~df["Invoice"].str.startswith("C", na=False)]       # cancellations
    df = df[df["Description"].notna() & (df["Quantity"] > 0)]   # no description / returns
    df = df[df["StockCode"].str.match(r"^\d{5}", na=False)]     # drop POST, M, DOT, ...
    print(f"rows: {n_raw:,} raw -> {len(df):,} kept")
    df = df[["Invoice", "StockCode", "InvoiceDate"]]
    df.to_csv(CACHE, index=False)
    return df
