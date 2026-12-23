# dm-final

Data Mining 期末專題：在零售交易中挖「只在某段時間密集」的 itemset。

- `final-proposal/`：提案投影片
- `final-report/`：期末報告投影片（`final-report.pdf`），概念圖在 `final-report/fig/*.tex`
- `analysis/`：M0–M4 實作與實驗

## 重現實驗

需要 Python 3.10+（pandas、numpy、scipy）；Complete Journey 的轉換需要 R。

```sh
python analysis/convert_datasets.py completejourney   # 另會產生商品類型層級 cjtype
python analysis/convert_datasets.py bakery
python analysis/convert_datasets.py sandwich          # 原始檔需用瀏覽器從 Mendeley 下載到 data/raw/sandwich/
# 測試五種方法，與論文例子、暴力法比對：
#   M0 全期 FP-Growth
#   M1 每月 FP-Growth（按月切分）
#   M2 Apriori-window 滑動視窗（計數門檻、比率門檻、顧客數條件）
#   M3 MSApriori，每個商品各自的 min_sup
#   M4 日曆規則（M1 中每年同月都頻繁的）
python analysis/test_mining.py
python analysis/run_experiments.py retail             # 也可換成 cjtype、bakery、hmtype、sandwich
python analysis/figure_data.py                        # 報告三張示意圖用的真實例子（需先跑 retail）
python analysis/course_questions.py flat              # 課堂提問的分析，也可換成 cj（需 R 與原始檔）、hm（需 H&M 原始檔）；結果在 analysis/out/course/
```

Online Retail II 第一次使用時需要 `data/transactions.csv`、`data/items_retail.csv`、`data/customers_retail.csv`（由 `online_retail_II.xlsx` 產生）。結果寫在 `analysis/out/<dataset>/`。

## 資料集

`data/` 內附四個資料集轉換後的檔案（`Invoice, StockCode, InvoiceDate` 三欄，另有品名表與顧客對照表），可以直接跑實驗。較大的交易檔以 gzip 壓縮，程式會直接讀取。

| 資料集 | 檔案 | 來源 | 授權 |
|---|---|---|---|
| Online Retail II | `transactions.csv` | [UCI Machine Learning Repository](https://archive.ics.uci.edu/dataset/502/online+retail+ii)，Chen, D. (2012) | CC BY 4.0 |
| Complete Journey（單品與商品類型） | `transactions_completejourney.csv.gz`、`transactions_cjtype.csv.gz` | [completejourney R 套件](https://github.com/bradleyboehmke/completejourney)，資料來自 84.51° | CC0 |
| Bread Basket | `transactions_bakery.csv` | [Kaggle: Bakery Sales Dataset](https://www.kaggle.com/datasets/akashdeepkuila/bakery) | CC0 |
| Sandwich Analytics | `transactions_sandwich.csv.gz` | [Mendeley Data](https://data.mendeley.com/datasets/9hntk3wbwc/1) | CC BY 4.0 |

這些檔案都經過修改：去除退貨與非商品列、每張收據每個品項只留一列；Online Retail II 只保留有顧客編號的發票；Complete Journey 另有合併成商品類型的版本；Sandwich Analytics 只保留全期營運的三家分店（1、2、4）。細節見 `analysis/convert_datasets.py`。

H&M 是 Kaggle 競賽資料，不能轉載，所以沒有附上。要重現需自行到[競賽頁面](https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations/data)登入並接受規則，下載 `transactions_train.csv` 與 `articles.csv` 到 `data/raw/hm/`，再執行：

```sh
python analysis/convert_datasets.py hm --customers 50000
python analysis/convert_datasets.py hm-items
```

## 編譯投影片

需要 [Typst](https://typst.app/)（以 0.14.2 測試）與 XeLaTeX，在 repo 根目錄執行：

```sh
final-report/fig/build-figs.sh                         # .tex 概念圖 → SVG
typst compile --root . final-report/final-report.typ
typst compile --root . final-proposal/final-proposal.typ
```
