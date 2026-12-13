"""Convert the extra datasets to the data/transactions.csv format: Invoice, StockCode, InvoiceDate.

Each output has one row per (basket, item), so a basket is the set of its StockCodes.
A matching items file maps StockCode to a readable Description for interpreting patterns.

Usage:
    python analysis/convert_datasets.py completejourney   # needs R; raw files in data/raw/completejourney/
                                                          # also writes the product-type level "cjtype"
    python analysis/convert_datasets.py bakery            # raw file in data/raw/bakery/
    python analysis/convert_datasets.py hm [--customers N]  # raw files in data/raw/hm/
    python analysis/convert_datasets.py hm-items          # once articles.csv is there: names + type level "hmtype"
    python analysis/convert_datasets.py sandwich          # raw files in data/raw/sandwich/

Outputs: data/transactions_<name>.csv, data/items_<name>.csv, data/customers_<name>.csv (not bakery)

Sources:
    completejourney  84.51° The Complete Journey, https://github.com/bradleyboehmke/completejourney/tree/master/data
                     (transactions.rds, products.rda)
    bakery           The Bread Basket, https://www.kaggle.com/datasets/akashdeepkuila/bakery
                     (bakery_sales_revised.csv; Bakery.csv swaps day and month when the day is <= 12)
    sandwich         Sandwich Analytics, https://data.mendeley.com/datasets/9hntk3wbwc/1
                     (E1_Receipts.csv, E3_Item_on_Receipt.csv, E4_Menu_Items.csv; download in a browser)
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


SANDWICH_STORES = (1, 2, 4)     # the stores open for the whole period, 2003-01 .. 2013-05


def sandwich() -> None:
    """Sandwich Analytics: receipts of a US sandwich chain, 2003-2013 (25 stores; 3 used).

    Kept: purchases (Return = False) of the stores open since January 2003. Dropped: the COUPONS
    category (not products). About half of the item numbers, including the best sellers, are
    missing from the published menu file; they are kept and named by their number.
    Receipt ids in the item file are cut at 26 characters, which only affects two-digit stores,
    so the three stores used here join exactly. No customer ids.
    """
    src = RAW / "sandwich"
    r = pd.read_csv(src / "E1_Receipts.csv", usecols=["Receipt_ID", "Store_Num", "Date", "Start_Time", "Return"],
                    dtype={"Receipt_ID": str, "Return": str, "Start_Time": str})
    n_all = len(r)
    r = r[r["Store_Num"].isin(SANDWICH_STORES) & (r["Return"] == "False")]
    r["InvoiceDate"] = pd.to_datetime(r["Date"] + " " + r["Start_Time"].fillna("00:00:00"), errors="coerce")
    r = r.dropna(subset=["InvoiceDate"])
    print(f"sandwich: {n_all:,} receipts -> {len(r):,} purchases in stores {SANDWICH_STORES}")
    it = pd.read_csv(src / "E3_Item_on_Receipt.csv", usecols=["Receipt_ID", "Inv_Num"],
                     dtype={"Receipt_ID": str, "Inv_Num": str})
    it = it.merge(r[["Receipt_ID", "InvoiceDate"]], on="Receipt_ID")
    menu = pd.read_csv(src / "E4_Menu_Items.csv", dtype={"Inv_Num": str})
    coupons = set(menu.loc[menu["Cat_Description"] == "COUPONS", "Inv_Num"])
    n_rows = len(it)
    it = it[~it["Inv_Num"].isin(coupons)]
    print(f"sandwich: {n_rows - len(it):,} coupon rows dropped; "
          f"{it['Receipt_ID'].nunique():,} of {len(r):,} receipts have items")
    tx = it.rename(columns={"Receipt_ID": "Invoice", "Inv_Num": "StockCode"})
    codes = pd.Series(tx["StockCode"].unique(), name="StockCode")
    items = codes.to_frame().merge(menu.rename(columns={"Inv_Num": "StockCode"}), on="StockCode", how="left")
    named = items["Item_Description"].notna()
    items["Description"] = (items["Item_Description"] + " (" + items["Sub_Cat_Description"].fillna("") + ")").where(
        named, "item " + items["StockCode"])
    print(f"sandwich: {int((~named).sum())} of {len(items)} items have no name in the menu file")
    save("sandwich", tx, items[["StockCode", "Description"]])


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dataset", choices=["completejourney", "bakery", "hm", "hm-items", "sandwich"])
    ap.add_argument("--customers", type=int, help="hm only: keep a random sample of this many customers")
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args()
    {"completejourney": completejourney, "bakery": bakery, "hm-items": hm_items, "sandwich": sandwich}.get(
        a.dataset, lambda: hm(a.customers, a.seed))()


if __name__ == "__main__":
    main()
