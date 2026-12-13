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
```

Online Retail II 第一次使用時需要 `data/transactions.csv`、`data/items_retail.csv`、`data/customers_retail.csv`（由 `online_retail_II.xlsx` 產生）。結果寫在 `analysis/out/<dataset>/`。

## 編譯投影片

需要 [Typst](https://typst.app/)（以 0.14.2 測試）與 XeLaTeX，在 repo 根目錄執行：

```sh
final-report/fig/build-figs.sh                         # .tex 概念圖 → SVG
typst compile --root . final-report/final-report.typ
typst compile --root . final-proposal/final-proposal.typ
```
