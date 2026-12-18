// Data Mining final project report (2026-12-06): dense pattern mining on retail transactions.
// Same template as final-proposal.typ. Every number is read from analysis/out/<dataset>/*.csv,
// written by analysis/run_experiments.py; concept figures are TikZ in fig/ (fig/build-figs.sh).
// Build from the repo root: typst compile --root . final-report/final-report.typ

#import "../slide-kit/core.typ": *
#import "../slide-kit/themes.typ": steel-blue-dots

#let theme = steel-blue-dots
#let title-slide = title-slide.with(theme: theme)
#show: body => deck(theme: theme, body)

#let survey-slide(title, subtitle: none, size: 17pt, title-color: theme.primary, subtitle-color: theme.muted, body) = page(fill: theme.background)[
  #pattern-layer(theme: theme)
  #stack(dir: ttb, spacing: 11pt,
    text(size: 30pt, weight: "bold", fill: title-color)[#title],
    line(length: 100%, stroke: 0.8pt + theme.border))
  #if subtitle != none { v(4pt); text(size: 17pt, style: "italic", fill: subtitle-color)[#subtitle] }
  #v(12pt)
  #set text(size: size)
  #set par(leading: 0.6em, spacing: 0.9em)
  #set list(spacing: 0.55em)
  #body
]
#let rd(v) = text(fill: theme.accent, weight: "bold")[#v]
#let hl = 0.6pt + theme.border
#let thin = 0.3pt + theme.border
#let paper-url = "https://arxiv.org/abs/2604.24122"
#let uci-url = "https://archive.ics.uci.edu/dataset/502/online+retail+ii"
#let cj-url = "https://github.com/bradleyboehmke/completejourney"
#let bakery-url = "https://www.kaggle.com/datasets/akashdeepkuila/bakery"
#let sandwich-url = "https://data.mendeley.com/datasets/9hntk3wbwc/1"
#let hm-url = "https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations/data"
#let blue-link(url, body) = link(url, underline(text(fill: rgb("#1a56db"), body)))
#let note(body) = align(center, text(size: 11.5pt, fill: theme.muted)[#body])
#let soft(body) = block(width: 100%, inset: 10pt, radius: 5pt, fill: theme.accent.lighten(92%), body)
#let heading2(body, size: 13pt) = text(size: size, weight: "bold", fill: theme.primary-dark, tracking: 0.06em)[#upper(body)]
#let icon(name, h: 26pt) = box(image("../final-proposal/final-proposal-fig/" + name + ".svg", height: h))
#let fig(name, ..args) = image("fig/" + name + ".svg", ..args)

// ── data ──
#let out(ds, f) = csv("../analysis/out/" + ds + "/" + f + ".csv", row-type: dictionary)
#let summary(ds) = json("../analysis/out/" + ds + "/summary.json")
#let R = summary("retail")
#let q1 = out("retail", "q1")
#let q2 = out("retail", "q2")
#let q3 = out("retail", "q3")
#let methods = out("retail", "methods")
#let ret = out("retail", "return")
#let rules = out("retail", "rules")
#let cases = out("retail", "cases")
#let monthly = out("retail", "monthly")
#let weekly = out("retail", "weekly_cases")
#let at(rows, key, val) = rows.find(r => r.at(key) == str(val))

// 12345 -> "12,345"
#let n(x) = {
  let s = str(int(calc.round(float(x))))
  let L = s.len()
  let o = ""
  for (i, c) in s.clusters().enumerate() {
    if i > 0 and calc.rem(L - i, 3) == 0 { o += "," }
    o += c
  }
  o
}
#let pct(x, d: 0) = str(calc.round(float(x) * 100, digits: d)) + "%"
#let d1(x) = { let v = calc.round(float(x), digits: 1); if v == calc.floor(v) { str(int(v)) + ".0" } else { str(v) } }
#let x1(x) = d1(x) + "×"

#let q1W(W) = at(q1, "W", W)
#let q3W(W) = at(q3, "W", W)
#let hid30 = float(q1W(30).hidden)

// One headline number with a caption under it.
#let stat(big, small, color: theme.accent) = stack(dir: ttb, spacing: 5pt,
  text(size: 30pt, weight: "bold", fill: color, big), text(size: 14pt, fill: theme.text, small))

#let rtable(columns: auto, left-cols: 1, size: 13pt, header, ..rows) = text(size: size, table(
  columns: columns, inset: (x: 8pt, y: 5.5pt), align: (x, _) => if x < left-cols { left } else { right },
  stroke: (x, _) => (left: if x > 0 { thin }),
  table.hline(stroke: hl), table.header(..header.map(h => text(weight: "bold", h))), table.hline(stroke: hl),
  ..rows, table.hline(stroke: hl)))


// ── Page 9 extension (analysis/overview_extension.py, analysis/shuffle_ci.py) ──
#let ov(f) = csv("../analysis/out/overview/" + f + ".csv", row-type: dictionary)
#let bursts = ov("bursts")
#let shuf = ov("shuffle_all_summary")
#let cats = ov("categories")
#let B(ds) = at(bursts, "dataset", ds)
#let S(ds, g) = shuf.find(r => r.dataset == ds and r.group.starts-with(g))
#let rng(r) = [#pct(r.beyond_chance) #text(size: 0.8em, fill: theme.muted)[(#pct(r.lo)–#pct(r.hi))]]
#let names = ("Online Retail II", "H&M", "Complete Journey", "Bread Basket")
#let names5 = ("Online Retail II", "H&M", "Sandwich Analytics", "Complete Journey", "Bread Basket")
#let row(ds) = {
  let b = B(ds)
  let s = S(ds, "hidden")
  (ds, b.W, n(b.hidden), if s != none { rng(s) } else [#pct(b.beyond_chance) #text(size: 0.8em, fill: theme.muted)[(3 shuffles)]], x1(b.rise_median), [#n(b.bursts) (#pct(b.burst_share))],
   pct(b.M1), pct(b.M3), if ds in ("Complete Journey", "Bread Basket") [--] else { pct(b.M4) }, rd(pct(b.at("Only M2"))))
}

#survey-slide([Overview: five methods on five datasets], size: 12.5pt)[
  #note[Hidden = dense in some window (M2) but not frequent overall (M0). Beyond chance from 20 date shuffles (95% range). Rise = peak local support ÷ global support; real burst = rise ≥ 2. M1–M4: share of the hidden itemsets each recovers. -- : under two years of data.]
  #v(2pt)
  #align(center, rtable(columns: 10, size: 13pt,
    ([Dataset], [$W$], [Hidden], [Beyond chance], [Median rise], [Real bursts], [M1], [M3], [M4], [Only M2]),
    ..names5.map(row).flatten()))
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr, 1fr), column-gutter: 14pt,
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Gifts & fashion: real bursts]
      - Gifts: #pct(B("Online Retail II").burst_share) of hidden patterns at least double; median rise #x1(B("Online Retail II").rise_median)
      - H&M: summer clothes Apr–Aug in both years, so M4 recovers #pct(B("H&M").M4) (gifts #pct(B("Online Retail II").M4))
      - ±1–2% over 20 shuffles: stable
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Sandwich chain: menu, not calendar]
      - #pct(B("Sandwich Analytics").burst_share) real bursts, median rise #x1(B("Sandwich Analytics").rise_median): items and add-ons sold hard for a few months (48 of 74 start by 2005)
      - 32% tie to no event; M4 0%: no pattern is dense in the same month of all 10 years
      - No customer ids: κ not applied
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Grocery: threshold wobble]
      - Hamburger + hot dog buns peak in BBQ season, but rise ≤ 2.2
      - #pct(B("Complete Journey").near_threshold) already sit at ≥ 1.5% overall (ρ = 2%); 70% contain milk
      - #B("Complete Journey").bursts real burst; M1, M3 find 85–88%
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Bakery: too small to trust]
      - Coffee + vegan mince pie before Christmas
      - Only M2 #pct(B("Bread Basket").at("Only M2")), but beyond chance #pct(S("Bread Basket", "hidden").beyond_chance), widest range (#pct(S("Bread Basket", "hidden").lo)–#pct(S("Bread Basket", "hidden").hi))
      - About 350 baskets per 7-day window
    ])
  #v(1fr)
  #soft[M2 adds most where demand #rd[jumps] (median rise ≥ 2) and the data is large: gifts, seasonal clothes, a changing menu. In steady groceries, "hidden" patterns are frequent pairs wobbling around ρ.]
]

// Beyond-chance range bar: track 0–100%, bar from lo to hi, dot at the mean.
#let rbar(r, color) = box(width: 100%, height: 12pt, {
  place(horizon, line(length: 100%, stroke: 0.5pt + theme.border))
  let lo = float(r.lo) * 100%
  let hi = float(r.hi) * 100%
  place(horizon, dx: lo, box(width: hi - lo, height: 6pt, radius: 3pt, fill: color.lighten(55%)))
  place(horizon, dx: float(r.beyond_chance) * 100% - 4pt, circle(radius: 4pt, fill: color, stroke: 1.5pt + theme.background))
})

#survey-slide([Overview: why the datasets differ], size: 12.5pt)[
  #v(2pt)
  #grid(columns: (1fr, 1.15fr, 1.1fr), column-gutter: 22pt,
    [
      #heading2(size: 11.5pt)[1. Real burst or wobble?]
      #v(4pt)
      #rtable(columns: 3, size: 12pt,
        ([Dataset], [Near ρ#super[a]], [Rise ≥ 2]),
        ..names5.map(ds => (ds.replace(" Analytics", ""), pct(B(ds).near_threshold), rd(pct(B(ds).burst_share)))).flatten())
      #text(size: 10pt, fill: theme.muted)[#super[a] global support ≥ 1.5% with ρ = 2%]
      #v(6pt)
      Complete Journey's (grocery) hidden patterns are frequent pairs (milk + cereal) that cross ρ for a few weeks. Online Retail II (gift) patterns jump from about 0.2% to 2% or more.
    ],
    [
      #heading2(size: 11.5pt)[2. Chance, measured 20×]
      #v(4pt)
      #text(size: 10.5pt, fill: theme.muted)[Beyond chance: dot = mean, bar = 95% range]\
      #text(size: 10.5pt, fill: theme.muted)[#box(circle(radius: 3.5pt, fill: theme.primary)) all hidden #h(8pt) #box(circle(radius: 3.5pt, fill: theme.accent)) real bursts (rise ≥ 2)]
      #v(4pt)
      #grid(columns: (auto, 1fr), column-gutter: 8pt, row-gutter: 5pt, align: horizon,
        ..names5.map(ds => {
          let b = S(ds, "bursts")
          (text(size: 11pt, weight: "bold")[#ds.replace("Online Retail II", "Online Retail").replace("Complete Journey", "Compl. Journey").replace(" Analytics", "")],
           stack(dir: ttb, spacing: 3pt, rbar(S(ds, "hidden"), theme.primary),
             if float(b.real) >= 2 { rbar(b, theme.accent) } else { box(height: 12pt, align(horizon, text(size: 9.5pt, fill: theme.muted)[only #n(b.real) real burst])) }))
        }).flatten(),
        [], grid(columns: (1fr, 1fr, 1fr), text(size: 9.5pt, fill: theme.muted)[0%], align(center, text(size: 9.5pt, fill: theme.muted)[50%]), align(right, text(size: 9.5pt, fill: theme.muted)[100%])))
      #v(6pt)
      #text(size: 11pt)[Chance sits in the wobbling patterns: for Online Retail II it drops from 11% to 2% among real bursts. Bakery is the exception: its windows are too small.]
    ],
    [
      #heading2(size: 11.5pt)[3. What the hidden patterns are]
      #v(4pt)
      #let c(ds, k) = at(cats.filter(r => r.dataset == ds), "category", k)
      #rtable(columns: 3, size: 12pt,
        ([Category], [Hidden], [Tied to]),
        [Lunch bag], pct(c("Online Retail II", "Lunch bag").share), [no event#super[b]],
        [Heart / love], pct(c("Online Retail II", "Heart / love").share), [Valentine's],
        [Baking], pct(c("Online Retail II", "Baking").share), [Valentine's],
        [Hot water bottle], pct(c("Online Retail II", "Hot water bottle").share), [Christmas],
        [Christmas], pct(c("Online Retail II", "Christmas").share), [Halloween#super[c]],
        table.hline(stroke: thin),
        [H&M summer tops], pct(c("H&M", "Summer tops/shorts").share), [Easter],
        [Grocery: milk], pct(c("Complete Journey", "Milk").share), [--])
      #text(size: 10pt, fill: theme.muted)[Online Retail II unless named. #super[b] likely back to school (p. 12).\ #super[c] Christmas stock bought in October (p. 10).]
    ])
  #v(1fr)
  #soft[Before mining local density, check the #rd[rise]: a dataset whose patterns barely move (rise ≈ 1) gains little from M2, and a small one needs a shuffle test before any pattern is trusted.]
]
