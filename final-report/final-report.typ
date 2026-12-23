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

// ───────────────────────── Title ─────────────────────────

#title-slide(
  eyebrow: [Data Mining #sym.dot.c Final project report],
  title: [Topic:\ mining locally dense itemsets\ in retail transactions],
  details: [2026-12-22
    #v(0.5em)
    #link("https://github.com/bear7066/dm-final/tree/main",
      text(size: 11pt, fill: theme.primary, underline[Repo: github.com/bear7066/dm-final]))],
)

// ───────────────────────── Contents ─────────────────────────

// Compact Contents as in final-proposal; entries link to section-mark(key) and show its page.
#let toc-items = (
  chapter-entry("objective", [Goals]),
  chapter-entry("setup", [Exp Setups]),
  chapter-entry("analysis", [Analysis]),
  chapter-entry("insights", [Extra Insights]),
  chapter-entry("conclusions", [Conclusions]),
  chapter-entry("answers", [Answers to Course Questions]),
  chapter-entry("distribution", [Work Distribution]),
)
#survey-slide([#contents-mark;Contents])[
  #v(1fr)
  #for item in toc-items {
    set text(size: 20pt)
    grid(columns: (auto, 1fr, auto), column-gutter: 10pt, align: bottom,
      item.at(0), box(width: 100%)[#repeat[ . ]], item.at(1))
    v(14pt)
  }
  #v(1fr)
]

// ───────────────────────── Goals ─────────────────────────

// Same slide as final-proposal page 4, with the five datasets in the last lines.
#let goal-q(n, key, body) = stack(dir: ttb, spacing: 10pt,
  line(length: 100%, stroke: 1.2pt + theme.accent),
  [#text(size: 28pt, weight: "bold", fill: theme.accent)[Q#n] #h(6pt) #heading2[#key]],
  text(size: 15pt, body))

#survey-slide([#section-mark("objective")Goals], size: 13.5pt)[
  #v(6pt)
  #text(size: 20pt, weight: "bold", fill: theme.primary)[Find the itemsets that are frequent only inside some time interval, and report their relevance to the calendar or human events.]
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr), column-gutter: 28pt,
    goal-q(1, [Hidden], [Which itemsets are dense in some interval but infrequent over the whole dataset?]),
    goal-q(2, [When], [Do their dense intervals line up with calendar events, or something else?]),
    goal-q(3, [Scale], [How does the window size change what is found? 7, 30 or 90 days?]))
  #v(1fr)
  #text(size: 15pt, weight: "bold")[#blue-link(uci-url)[UCI Online Retail II] #sym.dot.c #blue-link(cj-url)[Complete Journey] #sym.dot.c #blue-link(bakery-url)[Bread Basket] #sym.dot.c #blue-link(hm-url)[H&M] #sym.dot.c #blue-link(sandwich-url)[Sandwich Analytics]] \
  #text(size: 13.5pt)[Five transaction datasets (gift wholesale, grocery, bakery, fashion, sandwich chain) across Christmas, Valentine's Day, Mother's Day, ...]
  // #v(8pt)
  // #note[Method from #blue-link(paper-url)[Takahashi et al., arXiv:2604.24122 (2026)]. The paper tests it against promotion campaigns on grocery data. We apply it to a gift retailer and to the calendar.]
  #v(8pt)
]

// ───────────────────────── Data ─────────────────────────

#let CJ = summary("cjtype")
#let B = summary("bakery")
#let HM = summary("hmtype")
#let SW = summary("sandwich")
#survey-slide([#section-mark("setup")Datasets], size: 14pt)[
  #v(1fr)
  #rtable(columns: (auto, 1.1fr, auto, auto, auto, 2.3fr), left-cols: 3, size: 13pt,
    ([Dataset], [Shop], [Period], [Itemsets], [Items], align(left)[Event]),
    [#blue-link(uci-url)[*Online Retail II*]], [UK online gift wholesaler], [#R.first -- \ #R.last], n(R.baskets), n(R.items),
      align(left)[Valentine's, Mother's Day, Easter, Father's Day, Halloween, Christmas],
    [#blue-link(cj-url)[*Complete Journey*]], [US grocery chain, product type], [#CJ.first -- \ #CJ.last], n(CJ.baskets), n(CJ.items),
      align(left)[New Year, Super Bowl, Valentine's, Easter, Mother's Day, Memorial Day, Father's Day, Independence Day, Labor Day, Halloween, Thanksgiving, Christmas],
    [#blue-link(bakery-url)[*Bread Basket*]], [UK bakery, one shop], [#B.first -- \ #B.last], n(B.baskets), n(B.items),
      align(left)[Halloween, Christmas, New Year, Valentine's, Mother's Day, Easter],
    [#blue-link(hm-url)[*H&M*]], [Fashion, product type, 50k customers], [#HM.first -- \ #HM.last], n(HM.baskets), n(HM.items),
      align(left)[Black Friday, Christmas, Valentine's, Easter, Midsummer],
    [#blue-link(sandwich-url)[*Sandwich Analytics*]], [US sandwich chain, 3 stores open all 10 years], [#SW.first -- \ #SW.last], n(SW.baskets), n(SW.items),
      align(left)[The same 12 US holidays as Complete Journey, every year],
  )
  #v(14pt)
  *We chose these datasets to see whether the same patterns show up across many different events.*
  #v(1fr)
]

// ───────────────────────── Method ─────────────────────────

// Five methods, drawn as in final-proposal page 6: how each one counts the same purchases.
#let band(a, b, color, h: 16pt, dy: 0pt, stroke: none, body) = place(left + top, dx: a * 100%, dy: dy,
  rect(width: (b - a) * 100%, height: h, radius: 2pt, inset: 0pt, fill: color, stroke: stroke, align(center + horizon, body)))
#let marks(ts, color, h: 12pt, dy: 0pt) = for t in ts {
  place(left + top, dx: t * 100%, dy: dy, rect(width: 1.5pt, height: h, fill: color))
}
#let burst = (0.07, 0.31, 0.52, 0.7, 0.885, 0.893, 0.901, 0.908, 0.914, 0.922, 0.93, 0.938, 0.946, 0.954)
#let msapriori-url = "https://doi.org/10.1145/312129.312274"
#let calendar-url = "https://doi.org/10.1016/S0169-023X(02)00135-0"
#let cmp-h = 32pt
#let cmp-row(label, sub, found, body) = grid(
  columns: (250pt, 1fr), column-gutter: 16pt, align: horizon,
  [#text(size: 14pt, weight: "bold", fill: theme.primary)[#label] \ #text(size: 11pt, fill: theme.text)[#sub]],
  box(width: 100%, height: cmp-h, { body; marks(burst, if found { theme.accent } else { theme.text }, h: 16pt, dy: 8pt) }))
#let month-boxes(hot, hot-fill) = for m in range(12) {
  band(m / 12, (m + 1) / 12, if m in hot { hot-fill } else { white }, h: cmp-h, stroke: 0.7pt + theme.muted)[]
}

#survey-slide([Methodologies], size: 12.5pt)[
  #v(1fr)
  #cmp-row([M0 Global], [FP-Growth on all transactions], false,
    band(0, 1, white, h: cmp-h, stroke: 0.7pt + theme.muted)[])
  #v(7pt)
  #cmp-row([M1 Monthly], [FP-Growth per calendar month], false, month-boxes((10, 11), theme.muted.lighten(70%)))
  #v(7pt)
  #cmp-row([M2 Sliding window], [#blue-link(paper-url)[Apriori-window]], true, {
    place(left + horizon, line(length: 100%, stroke: 0.6pt + theme.border))
    band(0.874, 0.962, theme.accent.lighten(82%), h: cmp-h, stroke: 0.8pt + theme.accent)[]
  })
  #v(7pt)
  #cmp-row([M3 #blue-link(msapriori-url)[MSApriori]], [A minimum support set per item], false,
    band(0, 1, theme.primary.lighten(88%), h: cmp-h, stroke: 0.7pt + theme.muted)[])
  #v(7pt)
  #cmp-row([M4 #blue-link(calendar-url)[Calendar-based rules]], [Find itemsets monthly and pick up frequent one every two years], false,
    month-boxes((10, 11), theme.primary.lighten(80%)))
  #v(3pt)
  #grid(columns: (250pt, 1fr), column-gutter: 16pt,
    [], grid(columns: (1fr,) * 12, align: center, ..("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec").map(m => text(size: 10pt, fill: theme.text)[#m])))
  #v(14pt)
  #text(size: 13.5pt)[Only M2 returns an #text(fill: theme.accent, weight: "bold")[interval]. M1 and M4 return a month. M0 and M3 give no timing.]
  #v(1fr)
]

// Values from CONFIG in analysis/run_experiments.py (retail, cjtype, hmtype; bakery differs as noted).
#survey-slide([Settings for all experiments], size: 13.5pt)[
  #v(1fr)
  #grid(columns: (1.95fr, 1fr), column-gutter: 30pt, align: horizon,
    [
      #show table.cell.where(x: 0): set text(weight: "bold", fill: theme.primary-dark)
      #table(columns: (auto, auto, 1fr), inset: (x: 8pt, y: 8pt), align: left + horizon,
        stroke: (x, y) => (left: if x > 0 { thin }, top: if y > 1 { 0.5pt + luma(215) }),
        table.hline(stroke: hl), table.header(text(weight: "bold")[Parameter], text(weight: "bold")[Value], text(weight: "bold")[Meaning]), table.hline(stroke: hl),
        [$rho$ (M0, M1, M2)], [2%], [Minimum support: share of the transactions in scope],
        [$W$ (M2)], [7, 30, 90 days], [Sliding-window length; main results use 30],
        [Rules #rd[1]–#rd[3] (M2)], [#rd[1] #sym.gt.eq $rho dot n_l$ itemsets \ #rd[2] #sym.gt.eq $sigma_min = 10$ itemsets \ #rd[3] #sym.gt.eq $kappa = 5$ customers], [All counted with $X$ in the window; $n_l$ = transactions in it],
        table.hline(stroke: hl))
    ],
    [
      #heading2[Dense window (M2)]
      #v(2pt)
      $[l, l + W)$ is dense for $X$ when rules #rd[1]–#rd[3] all hold. They also hold for every subset of $X$, so the paper's pruning is still *exact*.
      #v(10pt)
      #heading2[Cost (Online Retail II)]
      #rtable(columns: (auto, 1fr, 1fr, 1fr), size: 13pt,
        ([$W$], [Counted], [Pruned], [Seconds]),
        ..(7, 30, 90).map(W => (str(W), n(q3W(W).counted), n(float(q3W(W).pruned_interval) + float(q3W(W).pruned_subset)), q3W(W).seconds)).flatten())
    ])
  #v(1fr)
]

// ───────────────────────── What the raw rule gets wrong ─────────────────────────

#let rc = at(rules, "rule", "count (paper)")
#let rl = at(rules, "rule", "local support (ours)")
#survey-slide([Two problems of the paper's rule on real data], size: 13.5pt)[
  #v(1fr)
  #grid(columns: (0.6fr, 1fr), column-gutter: 26pt, align: horizon,
    fig("rule", width: 100%),
    [
      #heading2[Counts rise on busy days #sym.arrow rule #rd[1]]
      #v(3pt)
      November has #rd[2.6×] as many itemsets as January. A fixed $sigma$ calls an item dense just because more people shop.
      #v(3pt)
      Dense days in the busiest 20% of days: count $sigma$ (paper) #rd(pct(rc.busiest_share)), local support (ours) #pct(rl.busiest_share). Unbiased would be 20%.
    ])
  #v(1fr)
  #heading2[One buyer can drive a pattern #sym.arrow rule #rd[3]]
  #v(3pt)
  #align(center, fig("kappa", width: 68%))
  #v(3pt)
  Without rule 3, we found #rd(n(R.no_kappa.hidden)) hidden patterns at $W = 30$. In #rd(pct(R.no_kappa.one_customer_majority)) of them, one customer bought most of the itemsets in the dense interval. With $kappa = 5$, we got #n(hid30) patterns and #pct(R.concentration.share_patterns_one_customer_majority) with a majority buyer.
  #v(1fr)
]

// ── Figures in the style of the proposal's Motivation and Expected Results, drawn from data ──
// One real pattern (analysis/figure_data.py): Christmas paper-chain kits.
#let ex = json("../analysis/out/retail/fig_example.json")

// Q1 (proposal: expected Q1): what M0 returns against what M2 returns, with the measured counts.
#let q1-result = box(width: 100%, height: 112pt, {
  place(left + top, dx: 0pt, dy: 2pt, circle(radius: 54pt, fill: theme.accent.lighten(82%).transparentize(30%), stroke: 0.8pt + theme.accent))
  place(left + top, dx: 10pt, dy: 62pt, circle(radius: 15pt, fill: theme.muted.lighten(70%), stroke: 0.8pt + theme.muted))
  place(left + top, dx: 10pt, dy: 62pt, box(width: 30pt, height: 30pt, align(center + horizon, text(size: 10pt, weight: "bold", fill: theme.text)[#n(R.m0)])))
  place(left + top, dx: 14pt, dy: 46pt, text(size: 9.5pt, weight: "bold", fill: theme.text)[M0])
  place(left + top, dx: 24pt, dy: 12pt, box(width: 76pt, align(center, text(size: 9.5pt, weight: "bold", fill: theme.accent)[M2 only \ = hidden])))
  place(left + top, dx: 28pt, dy: 40pt, box(width: 72pt, align(center, text(size: 19pt, weight: "bold", fill: theme.accent)[#n(hid30)])))
  place(left + top, dx: 122pt, dy: 6pt, box(width: 100% - 122pt, text(size: 11pt)[
    Every itemset of M0 is also dense in M2. \ \
    Product lifetimes explain little. Only #rd(pct(R.frequent_within_lifetime, d: 1)) of the hidden ones are frequent while all their items are on sale.]))
})

// Q2 (proposal: expected Q2): the event's lead-up window against what each method returns, Aug - Dec 2011.
#let q2-result = {
  let vw = ex.view
  let a0 = vw.start
  let span = vw.event + 6 - a0 + 1                      // axis ends on Dec 31
  let x(d) = (d - a0) / span * 100%
  let lane(label, color, body) = grid(columns: (62pt, 1fr), column-gutter: 8pt, align: horizon,
    text(size: 10.5pt, weight: "bold", fill: color)[#label], box(width: 100%, height: 17pt, body))
  let bar(a, b, fill, body) = if b >= a0 and a <= a0 + span {
    let aa = calc.max(a, a0)
    let bb = calc.min(b, a0 + span - 1)
    place(left + top, dx: x(aa), rect(width: x(bb + 1) - x(aa), height: 17pt, radius: 2pt, inset: 0pt, fill: fill, align(center + horizon, body)))
  }
  let ms = vw.month_starts
  let m-end(m) = if m == 12 { vw.end } else { ms.at(str(m + 1)) - 1 }
  box(width: 100%, {
    lane([Event], theme.primary-dark, {
      bar(vw.lead_start, vw.event, theme.primary.lighten(82%), text(size: 9.5pt, fill: theme.primary-dark)[assumed lead-up])
      bar(vw.event, vw.event + 1, theme.primary-dark, [])
    })
    v(4pt)
    lane([M2], theme.accent, for iv in ex.dense.at("30") {
      bar(iv.at(0), iv.at(1), theme.accent, text(size: 9.5pt, weight: "bold", fill: white)[dense interval, $W = 30$])
    })
    v(4pt)
    lane([M1], theme.text, for m in (8, 9, 10, 11, 12) {
      if ("2011-" + (if m < 10 { "0" } else { "" }) + str(m)) in ex.m1_months {
        bar(ms.at(str(m)), m-end(m), theme.muted.lighten(60%), text(size: 9.5pt)[#("Aug", "Sep", "Oct", "Nov", "Dec").at(m - 8)])
      }
    })
    v(4pt)
    lane([M4], theme.text, for m in ex.m4_months {
      if m >= 8 { bar(ms.at(str(m)), m-end(m), theme.primary.lighten(80%), text(size: 9.5pt)[every #("Aug", "Sep", "Oct", "Nov", "Dec").at(m - 8)]) }
    })
    v(3pt)
    grid(columns: (62pt, 1fr), column-gutter: 8pt, [],
      box(width: 100%, height: 12pt, {
        for m in (8, 9, 10, 11, 12) {
          place(left + top, dx: x(ms.at(str(m))), text(size: 9pt, fill: theme.muted)[#("Aug", "Sep", "Oct", "Nov", "Dec").at(m - 8) 1])
        }
        place(left + top, dx: x(vw.end) - 10pt, text(size: 9pt, fill: theme.muted)[data ends])
        place(left + top, dx: x(vw.event) - 14pt, text(size: 9pt, weight: "bold", fill: theme.primary-dark)[Dec 25])
      }))
  })
}

// Q3 (proposal: Motivation 1): the same purchases, and the dense intervals each window size returns.
#let q3-strip(label, W) = grid(
  columns: (64pt, 1fr), column-gutter: 10pt, align: horizon,
  text(size: 11.5pt, weight: "bold", fill: theme.accent)[#label],
  box(width: 100%, height: 18pt, {
    for iv in ex.dense.at(str(W)) {
      place(left + horizon, dx: iv.at(0) / ex.T * 100%, rect(width: (iv.at(1) + 1 - iv.at(0)) / ex.T * 100%, height: 18pt, radius: 2pt, fill: theme.accent.lighten(78%)))
    }
    place(left + horizon, line(length: 100%, stroke: 0.5pt + theme.border))
    for d in ex.purchases.dedup() {
      place(left + horizon, dx: d / ex.T * 100%, rect(width: 0.6pt, height: 10pt, fill: theme.accent))
    }
  }))
#let q3-result = stack(dir: ttb, spacing: 4pt,
  q3-strip([$W = 7$], 7), q3-strip([$W = 30$], 30), q3-strip([$W = 90$], 90),
  grid(columns: (64pt, 1fr), column-gutter: 10pt,
    [], text(size: 9.5pt, fill: theme.muted)[#box(width: 100%)[Dec 2009 #h(1fr) Dec 2010 #h(1fr) Dec 2011]]))

// ───────────────────────── Q1 ─────────────────────────

#let cv = cases.at(5)
#survey-slide([#section-mark("analysis")#text(fill: theme.accent)[Q1] Hidden], size: 14.5pt)[
  #grid(columns: (1.45fr, 1fr), column-gutter: 24pt,
    rtable(columns: (auto, auto, auto, auto, auto, auto), size: 12.5pt,
      ([$W$], [Dense (M2)], [Also in M0], [Hidden], [Shuffled hidden], [Beyond chance]),
      ..(7, 30, 90).map(W => { let r = q1W(W); (str(W), n(r.dense), n(r.in_m0), [#n(r.hidden) (#pct(r.hidden_ratio))], n(r.shuffled_hidden), rd(pct(r.beyond_chance))) }).flatten()),
    q1-result)
  #v(1fr)
  #align(center, fig("shuffle", width: 80%))
  #v(1fr)
  #soft[Global mining finds #n(R.m0) itemsets. We found #rd[#str(int(calc.round(hid30 / R.m0)))×] as many that were dense for a while. Take #emph[#cv.pattern]. It's in #rd[#pct(cv.global_support, d: 1)] of itemsets over two years and reaches #rd[#pct(cv.peak_support, d: 1)] in #cv.longest (#cv.customers_dense shops, before Valentine's Day). It wasn't dense in 2010, so M4 misses it too.]
]

#let mrow(m, what) = { let r = at(methods, "method", m); ([*#m* #what], n(r.itemsets), [#n(r.hidden_found) (#pct(r.hidden_share))], r.time) }
#let only = at(methods, "method", "Only M2")
#survey-slide([Q1: what the other methods recover], size: 15pt)[
  #v(1fr)
  #align(center, rtable(columns: (auto, auto, auto, auto), size: 15pt,
    ([Method], [Itemsets (size #sym.gt.eq 2)], [Hidden recovered], [Says when]),
    ..mrow("M0", [Global FP-Growth]), ..mrow("M1", [Monthly FP-Growth]), ..mrow("M2", [Apriori-window]),
    ..mrow("M3", [MSApriori]), ..mrow("M4", [Calendar-based]),
    table.hline(stroke: thin),
    [#rd[Only M2]: in none of M0, M1, M3, M4], [], rd[#n(only.hidden_found) (#pct(only.hidden_share))], [interval],
  ))
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr), column-gutter: 22pt,
    [*M1* finds most, but only says "this month", and misses short bursts (Q3).],
    [*M3* handles rare items. It recovers #pct(at(methods, "method", "M3").hidden_share) and gives no interval.],
    [*M4* needs the pattern in the same month of both years: #pct(at(methods, "method", "M4").hidden_share). Most patterns do not repeat.])
  #v(1fr)
]

// ───────────────────────── Overview (page 9): five methods on five datasets ─────────────────────────

// ── Page 9 extension (analysis/overview_extension.py, analysis/shuffle_ci.py) ──
#let ov(f) = csv("../analysis/out/overview/" + f + ".csv", row-type: dictionary)
#let bursts = ov("bursts")
#let shuf = ov("shuffle_all_summary")
#let cats = ov("categories")
#let OB(ds) = at(bursts, "dataset", ds)
#let OS(ds, g) = shuf.find(r => r.dataset == ds and r.group.starts-with(g))
#let rng(r) = [#pct(r.beyond_chance) #text(size: 0.8em, fill: theme.muted)[(#pct(r.lo)–#pct(r.hi))]]
#let names = ("Online Retail II", "H&M", "Complete Journey", "Bread Basket")
#let names5 = ("Online Retail II", "H&M", "Sandwich Analytics", "Complete Journey", "Bread Basket")
#let ov-row(ds) = {
  let b = OB(ds)
  let s = OS(ds, "hidden")
  (ds, b.W, n(b.hidden), if s != none { rng(s) } else [#pct(b.beyond_chance) #text(size: 0.8em, fill: theme.muted)[(3 shuffles)]], x1(b.rise_median), [#n(b.bursts) (#pct(b.burst_share))],
   pct(b.M1), pct(b.M3), if ds in ("Complete Journey", "Bread Basket") [--] else { pct(b.M4) }, rd(pct(b.at("Only M2"))))
}

#survey-slide([Overview: five methods on five datasets], size: 12.5pt)[
  #note[Hidden = dense in some window (M2) but not frequent overall (M0). Beyond chance from 20 date shuffles (95% range). Rise = peak local support ÷ global support; real burst = rise ≥ 2. M1–M4: share of the hidden itemsets each recovers. -- : under two years of data.]
  #v(2pt)
  #align(center, rtable(columns: 10, size: 13pt,
    ([Dataset], [$W$], [Hidden], [Beyond chance], [Median rise], [Real bursts], [M1], [M3], [M4], [Only M2]),
    ..names5.map(ov-row).flatten()))
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr, 1fr), column-gutter: 14pt,
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Gifts & fashion: real bursts]
      - Gifts: #pct(OB("Online Retail II").burst_share) of hidden patterns at least double; median rise #x1(OB("Online Retail II").rise_median)
      - H&M: summer clothes Apr–Aug in both years, so M4 recovers #pct(OB("H&M").M4) (gifts #pct(OB("Online Retail II").M4))
      - ±1–2% over 20 shuffles: stable
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Sandwich chain: menu, not calendar]
      - #pct(OB("Sandwich Analytics").burst_share) real bursts, median rise #x1(OB("Sandwich Analytics").rise_median): items and add-ons sold hard for a few months (48 of 74 start by 2005)
      - 32% tie to no event; M4 0%: no pattern is dense in the same month of all 10 years
      - No customer ids: κ not applied
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Grocery: threshold wobble]
      - Hamburger + hot dog buns peak in BBQ season, but rise ≤ 2.2
      - #pct(OB("Complete Journey").near_threshold) already sit at ≥ 1.5% overall (ρ = 2%); 70% contain milk
      - #OB("Complete Journey").bursts real burst; M1, M3 find 85–88%
    ],
    [
      #set text(size: 11pt)
      #heading2(size: 10.5pt)[Bakery: too small to trust]
      - Coffee + vegan mince pie before Christmas
      - Only M2 #pct(OB("Bread Basket").at("Only M2")), but beyond chance #pct(OS("Bread Basket", "hidden").beyond_chance), widest range (#pct(OS("Bread Basket", "hidden").lo)–#pct(OS("Bread Basket", "hidden").hi))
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
        ..names5.map(ds => (ds.replace(" Analytics", ""), pct(OB(ds).near_threshold), rd(pct(OB(ds).burst_share)))).flatten())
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
          let b = OS(ds, "bursts")
          (text(size: 11pt, weight: "bold")[#ds.replace("Online Retail II", "Online Retail").replace("Complete Journey", "Compl. Journey").replace(" Analytics", "")],
           stack(dir: ttb, spacing: 3pt, rbar(OS(ds, "hidden"), theme.primary),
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

// ───────────────────────── Q2 ─────────────────────────

#let ev-order = ("Valentine's Day", "Mother's Day (UK)", "Easter", "Father's Day", "Halloween", "Christmas", "no event")
#survey-slide([#text(fill: theme.accent)[Q2] When], size: 12.5pt)[
  #v(1fr)
  #grid(columns: (1.1fr, 1fr), column-gutter: 24pt,
    [
      #rtable(columns: (auto, auto, auto, auto, auto),
        ([Event (lift #sym.gt.eq 2)], [Days], [Patterns], [Shuffled], [Enrichment]),
        ..ev-order.map(e => { let r = at(q2, "event", e);
          (e, if r.base == "" [--] else { pct(r.base) }, [#n(r.tied) (#pct(r.tied_share))], pct(r.shuffled_share),
           if r.enrichment == "" [--] else if float(r.enrichment) >= 2 { rd(x1(r.enrichment)) } else { x1(r.enrichment) }) }).flatten())
    ],
    [
      #heading2[Reading]
      - Event window: the 30 days before the event. A pattern is tied to it when lift #sym.gt.eq 2: its share of dense days in the window over the window's share of all days.
      - $R_"event"$ averages #pct(R.hidden_r_event_mean) of dense days in event windows. The baseline is #pct(R.any_event_base). Overall, patterns are #rd[not tied] to event windows.
      - Halloween (#x1(at(q2, "event", "Halloween").enrichment)) and Father's Day (#x1(at(q2, "event", "Father's Day").enrichment)) are enriched, Christmas is #rd[under]-enriched (#x1(at(q2, "event", "Christmas").enrichment)).
      - The "Halloween" patterns are Christmas stock (next slide). The "Father's Day" ones are lunch bags, bunting and summer party goods.
    ])
  #v(1fr)
  #text(size: 11.5pt, weight: "bold", fill: theme.primary-dark)[#icon("christmas_tree", h: 14pt) #ex.pattern, 2011. We expected the lead-up. It was three months earlier.]
  #v(3pt)
  #q2-result
  #v(1fr)
]

#survey-slide([Q2: gift shops buy months ahead], size: 15pt)[
  #v(1fr)
  #align(center, fig("leadtime", width: 88%))
  #v(1fr)
  #grid(columns: (1fr, 1fr), column-gutter: 26pt,
    [#rd[Christmas items] had 88% of their dense days in Sep--Nov and 9% in December. A 30-day lead-up window catches almost none.],
    [#text(fill: theme.primary, weight: "bold")[Heart / love items]: peak in January, one month before Valentine's Day.])
  #v(6pt)
  #soft[*For a wholesaler,* the "event" comes 1--3 months before the calendar date. The lead time varies by event. M2 finds that lead time. Fixed event windows miss it.]
  #v(1fr)
]

// Monthly figure: hidden patterns dense in each month, real vs shuffled.
#let month-chart(rows, ch: 135pt, ticks: (0, 200, 400, 600), years: (("09", 1), ("2010", 12), ("2011", 12))) = {
  let vmax = calc.max(..rows.map(r => float(r.real)))
  let k = rows.len()
  grid(columns: (30pt, 1fr), column-gutter: 4pt, row-gutter: 4pt,
    box(height: ch, for t in ticks {
      place(top + right, dy: ch * (1 - t / vmax) - 6pt, text(size: 9pt, fill: theme.muted)[#t])
    }),
    box(width: 100%, height: ch, {
      for t in ticks.slice(1) { place(top + left, dy: ch * (1 - t / vmax), line(length: 100%, stroke: 0.3pt + theme.border)) }
      for (i, r) in rows.enumerate() {
        place(bottom + left, dx: (i + 0.12) / k * 100%, rect(width: 0.38 / k * 100%, height: ch * float(r.real) / vmax, radius: (top: 1.5pt), fill: theme.accent))
        place(bottom + left, dx: (i + 0.52) / k * 100%, rect(width: 0.38 / k * 100%, height: ch * float(r.shuffled) / vmax, radius: (top: 1.5pt), fill: theme.muted.lighten(45%)))
      }
      place(bottom + left, line(length: 100%, stroke: 0.6pt + theme.muted))
    }),
    [],
    box(width: 100%, height: 11pt, for (i, r) in rows.enumerate() {
      let m = int(r.month.slice(5))
      if calc.rem(m, 3) == 1 or m == 12 {
        place(top + left, dx: i / k * 100%, box(width: 1 / k * 100%, align(center, text(size: 8.5pt, fill: theme.muted)[#("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D").at(m - 1)])))
      }
    }),
    [],
    grid(columns: years.map(y => y.at(1) * 1fr), column-gutter: 2pt,
      ..years.map(y => y.at(0)).map(y => stack(dir: ttb, spacing: 2pt, line(length: 100%, stroke: 0.5pt + theme.muted), align(center, text(size: 9.5pt)[#y])))),
  )
}

#survey-slide([Q2: repeat patterns and other peaks], size: 14.5pt)[
  #v(1fr)
  #grid(columns: (1fr, 1.25fr), column-gutter: 24pt,
    [
      #heading2[Return: dense before the same event in 2010 and 2011]
      #v(4pt)
      #rtable(columns: (auto, auto, auto),
        ([Event], [Tied], [Both years]),
        ..ev-order.slice(0, 6).map(e => { let r = at(ret, "event", e); (e, n(r.tied), [#n(r.both_years) (#pct(r.share))]) }).flatten())
      #v(4pt)
      Most dense patterns are #rd[one-off]. The shop sells a new range the next year.
    ],
    [
      #heading2[Hidden patterns dense in each month]
      #v(2pt)
      #text(size: 10.5pt)[#box(width: 8pt, height: 8pt, fill: theme.accent) real #h(10pt) #box(width: 8pt, height: 8pt, fill: theme.muted.lighten(45%)) shuffled]
      #v(2pt)
      #month-chart(monthly)
      #v(6pt)
      462 patterns first became dense in #rd[Jun--Sep 2011]. 369 had no event. 9 of the top 10 items are lunch bags, so it is likely *back to school*, which we didn't list. Hot water bottles follow from August, probably the weather.
    ])
  #v(1fr)
]

// ───────────────────────── Cases ─────────────────────────

// Weekly local support of one case against its global support: the proposal's Motivation 2, with data.
#let weekly-chart(vals, global, ch: 105pt, ymax: 0.03) = {
  let k = vals.len()
  let y(v) = ch * (1 - v / ymax)
  grid(columns: (26pt, 1fr), column-gutter: 4pt, row-gutter: 3pt,
    box(height: ch, for t in (0, 1, 2, 3) { place(top + right, dy: y(t / 100) - 6pt, text(size: 9pt, fill: theme.muted)[#t%]) }),
    box(width: 100%, height: ch, {
      for (i, v) in vals.enumerate() {
        let hot = v >= 0.02
        place(bottom + left, dx: (i + 0.1) / k * 100%, rect(width: 0.8 / k * 100%, height: ch * calc.min(v, ymax) / ymax, fill: if hot { theme.accent } else { theme.border }))
      }
      place(bottom + left, line(length: 100%, stroke: 0.6pt + theme.muted))
      place(top + left, dy: y(0.02), line(length: 100%, stroke: (paint: theme.primary-dark, thickness: 1pt, dash: "dotted")))
      place(top + right, dy: y(0.02) - 13pt, text(size: 9.5pt, weight: "bold", fill: theme.primary-dark)[$rho = 2%$])
      place(top + left, dy: y(global), line(length: 100%, stroke: (paint: theme.accent, thickness: 1pt, dash: "dashed")))
      place(top + right, dy: y(global) - 13pt, text(size: 9.5pt, weight: "bold", fill: theme.accent)[2-year support = #pct(global, d: 1)])
    }),
    [],
    box(width: 100%, text(size: 9.5pt, fill: theme.muted)[Dec 2009 #h(1fr) Dec 2010 #h(1fr) Dec 2011]))
}

// ───────────────────────── Q3 ─────────────────────────

#survey-slide([#text(fill: theme.accent)[Q3] Scale], size: 13.5pt)[
  #v(1fr)
  #align(center, rtable(columns: (auto, auto, auto, auto, auto, auto, auto), size: 13.5pt,
    ([$W$ (days)], [Hidden], [Intervals / pattern], [Median length], [Touch #sym.lt.eq 1 event], [Beyond chance], [M1 finds in *no* month]),
    ..(7, 30, 90).map(W => { let r = q3W(W); (str(W), n(r.hidden), d1(r.intervals_per_pattern), [#n(r.median_len) days], pct(r.at_most_one_event), pct(q1W(W).beyond_chance),
      if W == 7 { rd(pct(r.missed_by_m1)) } else { pct(r.missed_by_m1, d: if W == 90 { 1 } else { 0 }) }) }).flatten()))
  #v(1fr)
  #grid(columns: (1.35fr, 1fr), column-gutter: 22pt, align: horizon,
    [
      #text(size: 11.5pt, weight: "bold", fill: theme.primary-dark)[#icon("christmas_tree", h: 14pt) #ex.pattern: each purchase, and the dense intervals]
      #v(4pt)
      #q3-result
    ],
    [
      - For promotions, *$W = 7$* catches short bursts. Plan a week's stock or ad.
      - *$W = 30$* gives about 2 months and helps plan what to stock before an event.
      - *$W = 90$* gives about 5 months for seasons. M1 already finds them.
    ])
  #v(1fr)
  #grid(columns: (1.35fr, 1fr), column-gutter: 22pt, align: horizon,
    fig("boundary", width: 100%),
    [#heading2[Why M1 misses the short ones] \ Calendar months can split a burst. #pct(q3W(7).cross_month) of the $W = 7$ intervals cross a month boundary. Each half is below $rho$.])
  #v(1fr)
]

// ───────────────────────── Extra insights ─────────────────────────
// ── Extra insights + revised conclusions (page-9 extension data in analysis/out/overview/) ──
#let hret = out("hmtype", "return")
#let noev = at(q2, "event", "no event")
#let retshares = ret.map(r => float(r.share))

// One insight card: letter, title, observation, evidence, so-what.
#let card(letter, title, obs, ev, so) = block(width: 100%, height: 305pt, breakable: false, inset: 12pt, radius: 6pt,
  stroke: 0.6pt + theme.border, fill: theme.background, {
    set par(leading: 0.55em, spacing: 0.7em)
    text(size: 24pt, weight: "bold", fill: theme.accent)[#letter]
    h(6pt)
    text(size: 14.5pt, weight: "bold", fill: theme.primary)[#title]
    v(2pt)
    text(size: 12pt, style: "italic", fill: theme.text)[#obs]
    v(4pt)
    heading2(size: 9.5pt)[Evidence]
    v(-2pt)
    set text(size: 11.5pt)
    ev
    v(1fr)
    block(width: 100%, inset: 8pt, radius: 4pt, fill: theme.accent.lighten(92%), text(size: 12pt)[#text(weight: "bold", fill: theme.accent)[So what: ] #so])
  })

#survey-slide([#section-mark("insights")Extra insights], subtitle: [What the three answers mean for a shop, and for whoever mines one], size: 12pt)[
  #v(2pt)
  #grid(columns: (1fr, 1fr, 1fr), column-gutter: 16pt,
    card("1", [The data sets the event], [Buyers move before the calendar, by a lead time that depends on the business, and the patterns expire.], [
      - Christmas items: 88% of dense days in Sep–Nov, 9% in December. Paper Chain Kit: three months early.
      - Bakery: the week before Mother's Day.
      - Gifts: only #pct(calc.min(..retshares))–#pct(calc.max(..retshares)) dense before the same event in both years; M4 recovers #pct(at(methods, "method", "M4").hidden_share). H&M seasons repeat: #pct(at(hret, "event", "Midsummer").share)–#pct(at(hret, "event", "Easter").share).
    ], [Learn each event's lead time from the data instead of a fixed window, and re-mine every season where the range changes.]),
    card("2", [M2 finds unlisted events], [Many dense intervals match no calendar event at all.], [
      - #pct(noev.tied_share) of hidden gift patterns tie to no event.
      - Jun–Sep 2011: 462 patterns, 369 with no event; lunch bags: back to school.
      - H&M: dresses, T-shirts, trousers dense only in Mar–May 2020, the lockdown.
      - Sandwich: add-ons and items selling hard for a few months, likely menu changes.
    ], [Use M2 to discover events (school terms, weather, lockdowns, promotions), not only to check a holiday list.]),
    card("3", [Two checks before mining], [The same method is worth a lot on one dataset and little on another.], [
      - Median rise vs Only M2: gifts #x1(OB("Online Retail II").rise_median) → #pct(OB("Online Retail II").at("Only M2")), H&M #x1(OB("H&M").rise_median) → #pct(OB("H&M").at("Only M2")), grocery #x1(OB("Complete Journey").rise_median) → #pct(OB("Complete Journey").at("Only M2")).
      - Grocery: #pct(OB("Complete Journey").near_threshold) of hidden patterns only wobble around ρ.
      - Beyond chance over 20 shuffles: Sandwich #pct(OS("Sandwich Analytics", "hidden").beyond_chance) (#pct(OS("Sandwich Analytics", "hidden").lo)–#pct(OS("Sandwich Analytics", "hidden").hi)), bakery only #pct(OS("Bread Basket", "hidden").beyond_chance) (#pct(OS("Bread Basket", "hidden").lo)–#pct(OS("Bread Basket", "hidden").hi)).
    ], [Look at the rise to see if M2 is worth it, and shuffle the dates to see if its results can be trusted.]),
  )
]

// ───────────────────────── Conclusion ─────────────────────────

#survey-slide([#section-mark("conclusions")Conclusions], size: 16pt)[
  #v(1fr)
  #set list(spacing: 0.95em)
  - M0 found #n(R.m0) itemsets, and our sliding window found #rd[#n(hid30)] more that were frequent only for a while.
  - Of those extra itemsets, #rd(pct(q1W(30).beyond_chance)) were beyond chance (#pct(OS("Online Retail II", "hidden").lo)–#pct(OS("Online Retail II", "hidden").hi) over 20 shuffles) and #rd(pct(only.hidden_share)) showed up only with M2.
  - Patterns showed up #rd[early]: Christmas items were dense mainly from September through November, heart-themed items in January. Most did not repeat the next year (#pct(calc.min(..retshares))–#pct(calc.max(..retshares))).
  - $W = 7$ days caught bursts, a month-long window caught events, and $W = 90$ days caught seasons.
  - We measured support within each window, required at least 5 distinct customers, and used shuffled dates to check for chance.
  - M2 pays off where demand #rd[jumps] (median rise ≥ 2) and the data is large: gifts, seasonal clothes, a changing menu. In grocery, #pct(OB("Complete Journey").near_threshold) of "hidden" patterns only wobble around ρ, and the bakery is too small to trust.
  #v(1fr)
]

// ───────────────────────── Answers to course questions ─────────────────────────
// Numbers from analysis/course_questions.py (analysis/out/course/).
#let crs(f) = out("course", f)
#let flat = crs("flat")
#let cjd = crs("cj_discount")
#let cjp = crs("cj_discount_patterns")
#let hmi = crs("hm_items")
#let hmp = crs("hm_patterns")
#let hmc = crs("hm_channel")
#let FL(ds) = at(flat, "dataset", ds)
#let CD(k) = at(cjd, "key", k)
#let pts(x) = str(calc.round(float(x) * 100, digits: 0)) + " pts"
#let x2(x) = str(calc.round(float(x), digits: 2)) + "×"
#let qhead(body) = text(size: 15pt, weight: "bold", fill: theme.primary)[#body]

#survey-slide([#section-mark("answers")Answers to course questions: 1. Complete Journey],
  subtitle: [Why so few hidden patterns? Can we see the store's discounts?], size: 13pt)[
  #grid(columns: (1fr, 1fr), column-gutter: 26pt,
    [
      #qhead[Few hidden patterns: grocery demand is flat]
      #v(2pt)
      #rtable(columns: (1fr, auto, auto, auto), size: 12.5pt,
        ([Dataset], [Peak / average], [Items that double], [Hidden]),
        [Gifts], x1(FL("retail").peak_over_global_median), pct(FL("retail").share_peak_ge_2), n(hid30),
        [Sandwiches], x1(FL("sandwich").peak_over_global_median), pct(FL("sandwich").share_peak_ge_2), OB("Sandwich Analytics").hidden,
        [Clothes], x1(FL("hmtype").peak_over_global_median), pct(FL("hmtype").share_peak_ge_2), OB("H&M").hidden,
        [#rd[Grocery]], rd(x2(FL("cjtype").peak_over_global_median)), rd(pct(FL("cjtype").share_peak_ge_2)), rd(OB("Complete Journey").hidden))
      #note[Peak / average: an item's best 30-day support over its overall support (median item).]
      - Yes, it is the grocery store. A hidden pattern is below ρ overall and above ρ in some window. People buy milk and bread all year, so only pairs already just under ρ can cross it.
      - #pct(OB("Complete Journey").near_threshold) of the #OB("Complete Journey").hidden hidden patterns are at 1.5% or more overall, 22 contain milk, and the median rise is #x2(OB("Complete Journey").rise_median).
      - A monthly split (M1) already finds #pct(OB("Complete Journey").M1) of them.
    ],
    [
      #qhead[Discounts: yes, in the short bursts]
      #v(2pt)
      Every sold line says if it had a shelf discount (#pct(CD("all").discounted_share) had). We did not mine with it, so it can check the guess.
      #v(2pt)
      #rtable(columns: (1fr, auto, auto), size: 12.5pt,
        ([Hidden patterns], [$W = 7$], [$W = 30$]),
        [Patterns], CD("W7").n, CD("W30").n,
        [Discount rate, dense days minus other days], rd[+#pts(CD("W7").median)], [+#pts(CD("W30").median)],
        [Patterns with more discounts when dense], rd(pct(CD("W7").share_positive)), pct(CD("W30").share_positive),
        [Same gap if the dense days are moved], pts(CD("W7").null_median), pts(CD("W30").null_median))
      #v(2pt)
      #let ex(name, label) = { let r = cjp.find(r => r.W == "7" and r.pattern.starts-with(name)); (label, pct(r.rate_dense), pct(r.rate_other)) }
      #rtable(columns: (1fr, auto, auto), size: 12pt,
        ([Dense for about a week], [Discounted then], [Other days]),
        ..ex("Tropical Fruit / Bananas + Stone Fruit", [Bananas + yellow peaches]),
        ..ex("Berries / Blueberries + Berries / Strawberries", [Blueberries + strawberries]),
        ..ex("Soft Drinks / Soft Drinks 12/18&15Pk Can + Melons", [Canned soft drinks + watermelon]))
      #v(2pt)
      - A week-long burst is a fair guess for a promotion week ($p = #calc.round(float(CD("W7").p_value), digits: 3)$ against moved days), but not proof: fruit in season is cheap and on offer at the same time.
    ])
]

#let HI(name) = at(hmi, "item", name)
#let HC(p) = at(hmc, "period", p)
#let HB(p) = at(crs("hm_baskets"), "period", p)
#let hm-only(y) = hmp.filter(r => r.dense == "only " + y)
#survey-slide([Answers to course questions: 2. H&M in the pandemic],
  subtitle: [Spring 2020 (15 Mar – 31 May) against the same dates in 2019], size: 13pt)[
  #grid(columns: (1fr, 1fr), column-gutter: 26pt,
    [
      #qhead[The shops closed, and the items changed]
      #v(2pt)
      - First four weeks: #n(HC("first 4 weeks of lockdown").store) lines sold in stores, against #n(HC("same 4 weeks 2019").store) a year before. Online went from #pct(HC("same 4 weeks 2019").online_share) to #rd(pct(HC("first 4 weeks of lockdown").online_share)) of sales.
      #v(2pt)
      #let it(name, label) = { let r = HI(name); (label, pct(r.spring19, d: 1), pct(r.spring20, d: 1), x2(r.yoy_spring), x2(r.did)) }
      #rtable(columns: (1fr, auto, auto, auto, auto), size: 12pt,
        ([Product type], [2019], [2020], [Change], [Net of winter]),
        ..it("Nightwear / Pyjama set", [Pyjama set]),
        ..it("Underwear / Bra", [Bra]),
        ..it("Underwear / Underwear bottom", [Underwear bottom]),
        ..it("Shoes / Sandals", [Sandals]),
        table.hline(stroke: thin),
        ..it("Garment Upper body / Blazer", [Blazer]),
        ..it("Accessories / Earring", [Earring]),
        ..it("Accessories / Bag", [Bag]),
        ..it("Socks & Tights / Underwear Tights", [Underwear tights]))
      #note[Share of baskets with the product type. Net of winter: the change divided by the change of Jan – mid-Mar, before the lockdown.]
      - Up: mostly what people wear at home. Down: what they wear to the office or to go out.
    ],
    [
      #qhead[The patterns changed too]
      #v(2pt)
      #grid(columns: (1fr, 1fr), column-gutter: 14pt,
        stat([#hm-only("2020").len()], [itemsets dense only in spring 2020]),
        stat([#hm-only("2019").len()], [dense in spring 2019, gone in 2020], color: theme.muted))
      #v(6pt)
      - #rd[New in 2020]: underwear bought with everyday clothes. Bra + trousers, bra + T-shirt, bra + dress, underwear bottom + trousers (6 of the #hm-only("2020").len()). Also dress + T-shirt + trousers.
      - #rd[Gone in 2020]: blouse + shirt, blouse + skirt, blouse + shorts (3 of the #hm-only("2019").len()).
      - Summer did not change: bikini top + bottom, shorts + T-shirt are dense in both years.
      #v(4pt)
      #soft[#text(size: 12pt)[*How far this goes.* The data has one lockdown and one earlier spring, so we see what changed, not why. Baskets were also a little larger (#calc.round(float(HB("spring 2019").types_per_basket), digits: 2) → #calc.round(float(HB("spring 2020").types_per_basket), digits: 2) product types), which lifts every pair. Product-type level, 50,000 sampled customers; the store and online counts use all customers.]]
    ])
]

// ───────────────────────── Distributions ─────────────────────────

// Work distribution, from the team. Names in Chinese (Songti TC).
#let who(body) = text(font: "Songti TC", body)
#survey-slide([#section-mark("distribution")Work Distribution], size: 14pt)[
  #v(1fr)
  #grid(columns: (1fr, auto), column-gutter: 26pt, align: top,
    table(columns: (1fr, auto), inset: (x: 8pt, y: 7pt), align: left,
      stroke: (x, y) => (left: if x > 0 { thin }, top: if y > 1 { 0.5pt + luma(215) }),
      table.hline(stroke: hl), table.header(text(weight: "bold")[Work], text(weight: "bold")[Member]), table.hline(stroke: hl),
      [Report], who[翁豪蔚、邵振皓、孫翊維],
      [Analysis and slide edits: pages 7, 8, 9], who[陳浚緯],
      [Analysis and slide edits: pages 10, 11, 16, 17], who[楊承恩],
      [Analysis and slide edits: pages 12, 13, 14], who[鄭光希],
      [Analysis and slide edits: page 15], who[黃思璇],
      [Dataset collection], who[翁豪蔚、黃思璇、邵振皓],
      [Define M0–M4, run experiments, team coordination, slide creation], who[王冠智],
      table.hline(stroke: hl)),
    table(columns: (auto, auto), inset: (x: 8pt, y: 7pt), align: (left, right),
      stroke: (x, y) => (left: if x > 0 { thin }, top: if y > 1 { 0.5pt + luma(215) }),
      table.hline(stroke: hl), table.header(text(weight: "bold")[Member], text(weight: "bold")[Share]), table.hline(stroke: hl),
      who[王冠智], [19%],
      who[邵振皓], [14%],
      who[翁豪蔚], [13.5%],
      who[楊承恩], [11%],
      who[陳浚緯], [11%],
      who[鄭光希], [10.5%],
      who[孫翊維], [10.5%],
      who[黃思璇], [10.5%],
      table.hline(stroke: hl),
      text(weight: "bold")[Total], text(weight: "bold")[100%],
      table.hline(stroke: hl)))
  #v(1fr)
]

#page(fill: theme.background)[
  #pattern-layer(theme: theme)
  #align(center + horizon, text(size: 72pt, weight: "bold", fill: theme.primary)[Thanks!])
]
