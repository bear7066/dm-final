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
python analysis/test_mining.py                        # 與論文例子、暴力法比對
python analysis/run_experiments.py retail             # 也可換成 cjtype、bakery
```

Online Retail II 第一次使用時需要 `data/transactions.csv`、`data/items_retail.csv`、`data/customers_retail.csv`（由 `online_retail_II.xlsx` 產生）。結果寫在 `analysis/out/<dataset>/`。

## 編譯投影片

需要 [Typst](https://typst.app/)（以 0.14.2 測試）與 XeLaTeX，在 repo 根目錄執行：

```sh
final-report/fig/build-figs.sh                         # .tex 概念圖 → SVG
typst compile --root . final-report/final-report.typ
typst compile --root . final-proposal/final-proposal.typ
```
