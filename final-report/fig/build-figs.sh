#!/bin/sh
# Build the concept figures: xelatex -> PDF -> SVG (included by final-report.typ).
# leadtime.csv is copied from analysis/out/retail/named_months.csv by the first step.
set -e
cd "$(dirname "$0")"
python3 -c "
import pandas as pd
d = pd.read_csv('../../analysis/out/retail/named_months.csv').set_index('group')
pd.DataFrame({'m': range(1, 13),
              'xmas': [d.loc['Christmas items', f'm{k}'] for k in range(1, 13)],
              'heart': [d.loc['Heart / love items', f'm{k}'] for k in range(1, 13)]}).to_csv('leadtime.csv', index=False)"
for f in rule kappa shuffle leadtime boundary; do
  xelatex -interaction=nonstopmode -halt-on-error "$f.tex" > /dev/null || { tail -30 "$f.log"; exit 1; }
  pdftocairo -svg "$f.pdf" "$f.svg"
done
rm -f *.aux *.log
