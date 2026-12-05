"""Convert the extra datasets to the data/transactions.csv format: Invoice, StockCode, InvoiceDate.

Each output has one row per (basket, item), so a basket is the set of its StockCodes.
A matching items file maps StockCode to a readable Description for interpreting patterns.

Usage:
    python analysis/convert_datasets.py completejourney   # needs R; raw files in data/raw/completejourney/
                                                          # also writes the product-type level "cjtype"
    python analysis/convert_datasets.py bakery            # raw file in data/raw/bakery/
    python analysis/convert_datasets.py hm [--customers N]  # raw files in data/raw/hm/
    python analysis/convert_datasets.py hm-items          # once articles.csv is there: names + type level "hmtype"

Outputs: data/transactions_<name>.csv, data/items_<name>.csv, data/customers_<name>.csv (not bakery)

Sources:
    completejourney  84.51° The Complete Journey, https://github.com/bradleyboehmke/completejourney/tree/master/data
                     (transactions.rds, products.rda)
    bakery           The Bread Basket, https://www.kaggle.com/datasets/akashdeepkuila/bakery
                     (bakery_sales_revised.csv; Bakery.csv swaps day and month when the day is <= 12)
    hm               H&M Personalized Fashion Recommendations,
                     https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations/data
                     (transactions_train.csv, articles.csv; needs a Kaggle login and accepting the rules)
"""
import argparse
import subprocess
import tempfile
from pathlib import Path

import pandas as pd

DATA = Path(__file__).parent.parent / "data"
RAW = DATA / "raw"

# Complete Journey departments that are not merchandise, like POST, M, DOT in Online Retail II.
CJ_NON_PRODUCT = {"FUEL", "COUPON", "MISCELLANEOUS", "POSTAL CENTER", "CNTRL/STORE SUP", "PROD-WHS SALES"}


def save(name: str, tx: pd.DataFrame, items: pd.DataFrame) -> None:
    n = len(tx)
    tx = tx.drop_duplicates(["Invoice", "StockCode"]).sort_values(["InvoiceDate", "Invoice", "StockCode"])
    tx[["Invoice", "StockCode", "InvoiceDate"]].to_csv(DATA / f"transactions_{name}.csv", index=False)
    items = items[items["StockCode"].isin(tx["StockCode"])].drop_duplicates("StockCode")
    items.sort_values("StockCode").to_csv(DATA / f"items_{name}.csv", index=False)
    sizes = tx.groupby("Invoice").size()
    print(f"{name}: {n:,} rows -> {len(tx):,} (basket, item) rows, {len(sizes):,} baskets, "
          f"{tx['StockCode'].nunique():,} items, mean basket size {sizes.mean():.2f}, "
          f"{tx['InvoiceDate'].min()} .. {tx['InvoiceDate'].max()}")


def save_customers(name: str, df: pd.DataFrame) -> None:
    """data/customers_<name>.csv: the customer (household) of each basket."""
    df[["Invoice", "Customer"]].drop_duplicates("Invoice").to_csv(DATA / f"customers_{name}.csv", index=False)


def completejourney() -> None:
    src = RAW / "completejourney"
    with tempfile.TemporaryDirectory() as tmp:
        # Timestamps are written in the stores' local time (America/New_York, as stored in the rds).
        r = f"""
        t <- readRDS("{src / 'transactions.rds'}")
        t$ts <- format(t$transaction_timestamp, "%Y-%m-%d %H:%M:%S")
        write.csv(t[, c("basket_id", "household_id", "product_id", "quantity", "ts")], "{tmp}/tx.csv", row.names = FALSE)
        load("{src / 'products.rda'}")
        write.csv(products, "{tmp}/products.csv", row.names = FALSE)
        """
        subprocess.run(["Rscript", "-e", r], check=True)
        tx = pd.read_csv(f"{tmp}/tx.csv", dtype={"basket_id": str, "household_id": str, "product_id": str})
        products = pd.read_csv(f"{tmp}/products.csv", dtype=str)
    tx = tx.merge(products[["product_id", "department"]], on="product_id", how="left")
    n_raw = len(tx)
    tx = tx[tx["quantity"] > 0]                                  # zero-quantity lines
    tx = tx[tx["department"].notna()]                            # product not in the product table
    tx = tx[~tx["department"].isin(CJ_NON_PRODUCT)]              # fuel, coupons, misc sales
    print(f"completejourney: dropped {n_raw - len(tx):,} of {n_raw:,} rows (qty <= 0, unknown or non-product)")
    tx = tx.rename(columns={"basket_id": "Invoice", "product_id": "StockCode", "ts": "InvoiceDate"})
    desc = products.fillna("").apply(
        lambda p: " / ".join(x for x in (p["department"], p["product_category"], p["product_type"],
                                         p["package_size"]) if x), axis=1)
    items = pd.DataFrame({"StockCode": products["product_id"], "Description": desc})
    save("completejourney", tx, items)
    save_customers("completejourney", tx.rename(columns={"household_id": "Customer"}))
    # Product-type level ("cjtype"): one UPC per brand and size splits the same need, e.g. hot dog buns.
    types = products.dropna(subset=["product_type"]).set_index("product_id")
    tt = tx[tx["StockCode"].isin(types.index)].copy()
    tt["StockCode"] = types.loc[tt["StockCode"], "product_type"].to_numpy()
    items = (types[["product_category", "product_type"]].drop_duplicates("product_type")
             .assign(Description=lambda d: d["product_category"] + " / " + d["product_type"])
             .rename(columns={"product_type": "StockCode"})[["StockCode", "Description"]])
    save("cjtype", tt, items)
    save_customers("cjtype", tt.rename(columns={"household_id": "Customer"}))


def bakery() -> None:
    df = pd.read_csv(RAW / "bakery" / "bakery_sales_revised.csv")
    df["InvoiceDate"] = pd.to_datetime(df["date_time"], format="%m/%d/%Y %H:%M")
    tx = pd.DataFrame({"Invoice": df["Transaction"].astype(str), "StockCode": df["Item"],
                       "InvoiceDate": df["InvoiceDate"]})
    # Items have names but no codes, so the name is the StockCode.
    items = pd.DataFrame({"StockCode": df["Item"], "Description": df["Item"]})
    save("bakery", tx, items)


def hm(customers: int | None, seed: int) -> None:
    src = RAW / "hm"
    df = pd.read_csv(src / "transactions_train.csv", usecols=["t_dat", "customer_id", "article_id"],
                     dtype={"customer_id": "category", "article_id": str})  # pyarrow engine drops the leading 0
    if customers:
        ids = df["customer_id"].drop_duplicates().sample(customers, random_state=seed)
        df = df[df["customer_id"].isin(ids)]
        print(f"hm: sampled {customers:,} customers (seed {seed})")
    # No receipt id: one basket = one customer on one day. Dates have no time of day.
    df["InvoiceDate"] = pd.to_datetime(df["t_dat"])
    df["Invoice"] = df.groupby(["InvoiceDate", "customer_id"], observed=True, sort=True).ngroup().astype(str)
    tx = df.rename(columns={"article_id": "StockCode"})[["Invoice", "StockCode", "InvoiceDate"]]
    # The sample is still called "hm" so run_experiments.py finds it; the size is printed above.
    save("hm", tx, hm_names(tx["StockCode"].unique()))
    save_customers("hm", df.rename(columns={"customer_id": "Customer"}))


def hm_names(codes) -> pd.DataFrame:
    """StockCode -> "name / product type / colour" from articles.csv, or the code itself if it is missing."""
    f = RAW / "hm" / "articles.csv"
    if not f.exists():
        print("hm: articles.csv not found, items are named by article_id; rerun `hm-items` once it is there")
        return pd.DataFrame({"StockCode": codes, "Description": codes})
    art = pd.read_csv(f, dtype={"article_id": str},
                      usecols=["article_id", "prod_name", "product_type_name", "colour_group_name"])
    return pd.DataFrame({"StockCode": art["article_id"],
                         "Description": art["prod_name"] + " / " + art["product_type_name"]
                         + " / " + art["colour_group_name"]})


def hm_items() -> None:
    """Once articles.csv is there: rebuild data/items_hm.csv, and write the product-type level "hmtype".

    Articles are too sparse to mine (top article in 0.44% of baskets, 4 pairs at 0.05%): one id per
    colour, a new range every season. Product types (Trousers, Bikini top, ...) are the level that
    can be dense, like product types in Complete Journey.
    """
    tx = pd.read_csv(DATA / "transactions_hm.csv", dtype={"Invoice": str, "StockCode": str},
                     parse_dates=["InvoiceDate"])
    codes = tx["StockCode"].unique()
    items = hm_names(codes)
    items[items["StockCode"].isin(codes)].sort_values("StockCode").to_csv(DATA / "items_hm.csv", index=False)
    art = pd.read_csv(RAW / "hm" / "articles.csv", dtype={"article_id": str},
                      usecols=["article_id", "product_type_name", "product_group_name"]).set_index("article_id")
    tt = tx[tx["StockCode"].isin(art.index)].copy()
    tt["StockCode"] = art.loc[tt["StockCode"], "product_type_name"].to_numpy()
    types = (art.drop_duplicates("product_type_name")
             .assign(Description=lambda d: d["product_group_name"] + " / " + d["product_type_name"])
             .rename(columns={"product_type_name": "StockCode"})[["StockCode", "Description"]])
    save("hmtype", tt, types)
    pd.read_csv(DATA / "customers_hm.csv", dtype=str).to_csv(DATA / "customers_hmtype.csv", index=False)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dataset", choices=["completejourney", "bakery", "hm", "hm-items"])
    ap.add_argument("--customers", type=int, help="hm only: keep a random sample of this many customers")
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args()
    {"completejourney": completejourney, "bakery": bakery, "hm-items": hm_items}.get(
        a.dataset, lambda: hm(a.customers, a.seed))()


if __name__ == "__main__":
    main()
