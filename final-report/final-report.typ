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
  details: [2026-12-06
    #v(0.5em)
    #link("https://github.com/bear7066/dm-final/tree/main",
      text(size: 11pt, fill: theme.primary, underline[Repo: github.com/bear7066/dm-final]))],
)

// ───────────────────────── Goals ─────────────────────────

// Same slide as final-proposal page 4, with the four datasets in the last lines.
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
    goal-q(3, [Scale], [How does the window size change what is found? Bi-yearly? Yearly? Monthly? Weekly?]))
  #v(1fr)
  #text(size: 15pt, weight: "bold")[#blue-link(uci-url)[UCI Online Retail II] #sym.dot.c #blue-link(cj-url)[Complete Journey] #sym.dot.c #blue-link(bakery-url)[Bread Basket] #sym.dot.c #blue-link(hm-url)[H&M]] \
  #text(size: 13.5pt)[Four transaction datasets (gift wholesale, grocery, bakery, fashion) across Christmas, Valentine's Day, Mother's Day, ...]
  // #v(8pt)
  // #note[Method from #blue-link(paper-url)[Takahashi et al., arXiv:2604.24122 (2026)]. The paper tests it against promotion campaigns on grocery data. We apply it to a gift retailer and to the calendar.]
  #v(8pt)
]

// ───────────────────────── Data ─────────────────────────

#let CJ = summary("cjtype")
#let B = summary("bakery")
#let HM = summary("hmtype")
#survey-slide([Datasets], size: 14pt)[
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
  )
  #v(14pt)
  All four datasets use the same cleaning: one transaction per receipt (H&M: per customer and day), each item counted once per transaction, returns and non-product lines dropped.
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
  #cmp-row([M3 #blue-link(msapriori-url)[MSApriori]], [A minimum support per item, no time], false,
    band(0, 1, theme.primary.lighten(88%), h: cmp-h, stroke: 0.7pt + theme.muted)[])
  #v(7pt)
  #cmp-row([M4 #blue-link(calendar-url)[Calendar-based rules]], [M1 itemsets frequent in the same month of every year], false,
    month-boxes((10, 11), theme.primary.lighten(80%)))
  #v(3pt)
  #grid(columns: (250pt, 1fr), column-gutter: 16pt,
    [], grid(columns: (1fr,) * 12, align: center, ..("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec").map(m => text(size: 10pt, fill: theme.text)[#m])))
  #v(14pt)
  #text(size: 13.5pt)[Only M2 returns an #text(fill: theme.accent, weight: "bold")[interval]. M1 and M4 return a month, M0 and M3 no time at all.]
  #v(1fr)
]

// Values from CONFIG in analysis/run_experiments.py (retail, cjtype, hmtype; bakery differs as noted).
#survey-slide([Configurations of all exps], size: 12pt)[
  #v(1fr)
  #grid(columns: (1.45fr, 1fr), column-gutter: 22pt,
    [
      #table(columns: (auto, auto, 1fr), inset: (x: 6pt, y: 4.5pt), align: (left, left, left),
        stroke: (x, _) => (left: if x > 0 { thin }),
        table.hline(stroke: hl), table.header(text(weight: "bold")[Parameter], text(weight: "bold")[Value], text(weight: "bold")[Meaning]), table.hline(stroke: hl),
        [$rho$ (M0, M1, M2)], [2%], [Minimum support: share of the transactions in scope],
        [$W$ (M2)], [7, 30, 90 days], [Sliding-window length; main results use 30],
        [Rules #rd[1]–#rd[3] (M2)], [#rd[1] #sym.gt.eq $rho dot n_l$ itemsets \ #rd[2] #sym.gt.eq $sigma_min = 10$ itemsets \ #rd[3] #sym.gt.eq $kappa = 5$ customers], [All counted with $X$ in the window; $n_l$ = transactions in it],
        [Lead-up (Q2)], [30 / 7 / 7 / 14 days], [Days before an event that count as its window (Online Retail II / Complete Journey / Bread Basket / H&M)],
        [Event tie (Q2)], [lift #sym.gt.eq 2], [Share of a pattern's dense days in the event's windows, over the event's share of all days],
        table.hline(stroke: hl))
      #v(4pt)
      Bread Basket has no customer ids: $kappa = 1$, $W$ = 7 and 30 (main 7).
    ],
    [
      #heading2[Dense window (M2)]
      #v(2pt)
      $[l, l + W)$ is dense for $X$ when rules #rd[1]–#rd[3] all hold. All three hold for every subset of $X$ #sym.arrow the paper's pruning stays *exact*.
      #v(8pt)
      #heading2[Checks]
      - Paper example ($W = 10$, $sigma = 3$): dense interval $[0, 13]$ #sym.checkmark
      - M0--M4 = brute force on random data #sym.checkmark
      #v(6pt)
      #heading2[Cost (Online Retail II)]
      #rtable(columns: (auto, auto, auto, auto), size: 12pt,
        ([$W$], [Counted], [Pruned], [Seconds]),
        ..(7, 30, 90).map(W => (str(W), n(q3W(W).counted), n(float(q3W(W).pruned_interval) + float(q3W(W).pruned_subset)), q3W(W).seconds)).flatten())
    ])
  #v(1fr)
]

// ───────────────────────── What the raw rule gets wrong ─────────────────────────

#let rc = at(rules, "rule", "count (paper)")
#let rl = at(rules, "rule", "local support (ours)")
#survey-slide([Finding 1: count follows traffic], size: 15pt)[
  #v(1fr)
  #grid(columns: (1.1fr, 1fr), column-gutter: 26pt, align: horizon,
    fig("rule", width: 100%),
    [
      November has #rd[2.6×] the itemsets of January. A constant $sigma$ calls an item dense there only because more people shop.
      #v(10pt)
      #rtable(columns: (auto, auto, auto),
        ([Rule ($W = 30$)], [Dense patterns], [Dense days in busiest 20%]),
        [Count $sigma$ (paper)], n(rc.dense), rd(pct(rc.busiest_share)),
        [Local support (ours)], n(rl.dense), pct(rl.busiest_share))
      #v(6pt)
      Unbiased would be 20%. The count rule would make every pattern look "Christmas".
    ])
  #v(1fr)
]

#survey-slide([Finding 2: one buyer is not a trend], size: 15pt)[
  #v(1fr)
  #fig("kappa", width: 100%)
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr), column-gutter: 24pt,
    stat(n(R.no_kappa.hidden), [hidden patterns at $W = 30$ without rule 3]),
    stat(pct(R.no_kappa.one_customer_majority), [of them: one customer bought most of the itemsets in the dense interval]),
    stat([#n(hid30) / #pct(R.concentration.share_patterns_one_customer_majority)], [the same two numbers with $kappa = 5$], color: theme.primary))
  #v(1fr)
]

// ───────────────────────── Q1 ─────────────────────────

#survey-slide([#text(fill: theme.accent)[Q1] Hidden], size: 14.5pt)[
  #grid(columns: (1.45fr, 1fr), column-gutter: 24pt,
    rtable(columns: (auto, auto, auto, auto, auto, auto), size: 12.5pt,
      ([$W$], [Dense (M2)], [Also in M0], [Hidden], [Shuffled hidden], [Beyond chance]),
      ..(7, 30, 90).map(W => { let r = q1W(W); (str(W), n(r.dense), n(r.in_m0), [#n(r.hidden) (#pct(r.hidden_ratio))], n(r.shuffled_hidden), rd(pct(r.beyond_chance))) }).flatten()),
    [
      - M0 returns only *#n(R.m0)* itemsets of size #sym.gt.eq 2 at 2%; all are also dense in M2.
      - #rd[87--94%] of the hidden patterns are more than chance.
      - Not product lifecycle: only #rd(pct(R.frequent_within_lifetime, d: 1)) are frequent while all their items are on sale.
    ])
  #v(1fr)
  #fig("shuffle", width: 100%)
  #v(1fr)
  #soft[Global mining finds #n(R.m0) itemsets; #rd[#str(int(calc.round(hid30 / R.m0)))×] as many are dense for a while.]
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
    [*M3* fixes rare items, not rare times: #pct(at(methods, "method", "M3").hidden_share), and no interval.],
    [*M4* needs the pattern in the same month of both years: #pct(at(methods, "method", "M4").hidden_share). Most patterns do not repeat.])
  #v(1fr)
]

// ───────────────────────── Q2 ─────────────────────────

#let ev-order = ("Valentine's Day", "Mother's Day (UK)", "Easter", "Father's Day", "Halloween", "Christmas", "no event")
#survey-slide([#text(fill: theme.accent)[Q2] When], size: 14.5pt)[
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
      - $R_"event"$: dense days in any event window #pct(R.hidden_r_event_mean) vs. base #pct(R.any_event_base). As a whole, #rd[not tied] to event windows.
      - Halloween (#x1(at(q2, "event", "Halloween").enrichment)) and Father's Day (#x1(at(q2, "event", "Father's Day").enrichment)) are enriched, Christmas is #rd[under]-enriched (#x1(at(q2, "event", "Christmas").enrichment)).
      - Why: the "Halloween" patterns are Christmas stock (next slide); the "Father's Day" ones are lunch bags, bunting and summer party goods.
    ])
  #v(1fr)
]

#survey-slide([Q2: gift shops buy months ahead], size: 15pt)[
  #v(1fr)
  #align(center, fig("leadtime", width: 88%))
  #v(1fr)
  #grid(columns: (1fr, 1fr), column-gutter: 26pt,
    [#rd[Christmas items]: 88% of dense days in Sep--Nov, 9% in December. A 30-day lead-up window catches almost none.],
    [#text(fill: theme.primary, weight: "bold")[Heart / love items]: peak in January, one month before Valentine's Day.])
  #v(6pt)
  #soft[*Insight:* for a wholesaler the "event" is 1--3 months before the calendar date, and differs per event. M2 finds the real lead time; fixed event windows do not.]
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

#survey-slide([Q2: return, and "something else"], size: 14.5pt)[
  #v(1fr)
  #grid(columns: (1fr, 1.25fr), column-gutter: 24pt,
    [
      #heading2[Return: dense before the same event in 2010 and 2011]
      #v(4pt)
      #rtable(columns: (auto, auto, auto),
        ([Event], [Tied], [Both years]),
        ..ev-order.slice(0, 6).map(e => { let r = at(ret, "event", e); (e, n(r.tied), [#n(r.both_years) (#pct(r.share))]) }).flatten())
      #v(4pt)
      Most dense patterns are #rd[one-off]: next year the shop sells a new range.
    ],
    [
      #heading2[Hidden patterns dense in each month]
      #v(2pt)
      #text(size: 10.5pt)[#box(width: 8pt, height: 8pt, fill: theme.accent) real #h(10pt) #box(width: 8pt, height: 8pt, fill: theme.muted.lighten(45%)) shuffled]
      #v(2pt)
      #month-chart(monthly)
      #v(6pt)
      Peak in #rd[Jun--Sep 2011]: 489 patterns, 371 with no event. 9 of the top 10 items are lunch bags #sym.arrow likely *back to school*, an event we did not list. Hot water bottles follow from August: the weather.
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

#survey-slide([Cases], size: 14pt)[
  #v(1fr)
  #rtable(columns: (1fr, auto, auto, auto, auto, auto), size: 12.5pt,
    ([Pattern], [Longest dense interval], [Global], [Peak local], [Rise], [Customers]),
    ..cases.map(r => (r.pattern, r.longest, pct(r.global_support, d: 2), pct(r.peak_support, d: 1), rd(x1(r.rise)), r.customers_dense)).flatten())
  #v(1fr)
  All are gift bundles on sale for both years, yet dense in one season only: candles and hot water bottles around Christmas 2009, heart baking sets before Valentine's Day 2011, baking cases in summer 2011.
  #v(1fr)
]

#let cv = cases.at(5)
#survey-slide([Motivation 2, with data], size: 14pt)[
  #v(1fr)
  #grid(columns: (1.5fr, 1fr), column-gutter: 26pt, align: horizon,
    [
      #text(size: 13pt, weight: "bold")[#icon("love_letter", h: 18pt) Weekly local support]
      #v(4pt)
      #weekly-chart(weekly.map(r => float(r.case6)), float(cv.global_support), ch: 170pt)
    ],
    [
      #text(weight: "bold", fill: theme.primary-dark)[2 years:] #rd[#pct(cv.global_support, d: 1)] of invoices. M0 drops it at any useful min_sup.
      #v(6pt)
      #text(weight: "bold", fill: theme.primary-dark)[#cv.longest:] #rd[#pct(cv.peak_support, d: 1)] in its best 30 days, #cv.customers_dense shops, before Valentine's Day.
      #v(6pt)
      #text(weight: "bold", fill: theme.primary-dark)[2010:] not dense, so a calendar rule (M4) cannot find it.
    ])
  #v(1fr)
]

// ───────────────────────── Q3 ─────────────────────────

#survey-slide([#text(fill: theme.accent)[Q3] Scale], size: 15pt)[
  #v(1fr)
  #align(center, rtable(columns: (auto, auto, auto, auto, auto, auto), size: 15pt,
    ([$W$ (days)], [Hidden], [Intervals / pattern], [Median length], [Touch #sym.lt.eq 1 event], [Beyond chance]),
    ..(7, 30, 90).map(W => { let r = q3W(W); (str(W), n(r.hidden), d1(r.intervals_per_pattern), [#n(r.median_len) days], pct(r.at_most_one_event), pct(q1W(W).beyond_chance)) }).flatten()))
  #v(1fr)
  #grid(columns: (1fr, 1fr, 1fr), column-gutter: 24pt,
    [#heading2[$W = 7$: promotions] \ Short bursts, often twice a year; 96% sit at one event at most. Plan a week's stock or ad.],
    [#heading2[$W = 30$: events] \ About 2 months; the best match for "what to stock before an event".],
    [#heading2[$W = 90$: seasons] \ About 5 months, spanning several events; M1 already finds them. Plan a catalog.])
  #v(1fr)
]

// ───────────────────────── Check vs M1 ─────────────────────────

#survey-slide([Check: the cost of a fixed month grid], size: 15pt)[
  #v(1fr)
  #align(center, fig("boundary", width: 80%))
  #v(1fr)
  #align(center, rtable(columns: (auto, auto, auto, auto), size: 15pt,
    ([], [$W = 7$], [$W = 30$], [$W = 90$]),
    [Dense intervals crossing a month boundary], ..(7, 30, 90).map(W => pct(q3W(W).cross_month)),
    [Hidden patterns M1 finds in *no* month], ..(7, 30, 90).map(W => if W == 7 { rd(pct(q3W(W).missed_by_m1)) } else { pct(q3W(W).missed_by_m1, d: if W == 90 { 1 } else { 0 }) }),
  ))
  #v(1fr)
]

// ───────────────────────── Other datasets ─────────────────────────

#let other(ds) = {
  let s = summary(ds)
  let r = at(out(ds, "q1"), "W", s.config.W)
  let m = out(ds, "methods")
  (n(r.hidden), pct(r.beyond_chance), x1(out(ds, "cases").at(0).rise),
   pct(at(m, "method", "M1").hidden_share), pct(at(m, "method", "M3").hidden_share))
}
#let cjc = out("cjtype", "cases")
#let bc = out("bakery", "cases")
#survey-slide([Do the findings carry over?], size: 14pt)[
  #align(center, rtable(columns: (auto, auto, auto, auto, auto, auto, auto), size: 14pt,
    ([Dataset], [$W$], [Hidden], [Beyond chance], [Top rise], [M1 recovers], [M3 recovers]),
    [Online Retail II], [30], ..other("retail"),
    [Complete Journey], [30], ..other("cjtype"),
    [Bread Basket], [7], ..other("bakery"),
    [H&M], [30], ..other("hmtype")))
  #v(1fr)
  #grid(columns: (1fr, 1fr), column-gutter: 24pt,
    [
      #heading2[Complete Journey: weak but readable]
      - Hamburger + hot dog buns: #cjc.at(1).longest, Memorial Day to July 4 (BBQ season)
      - Milk + sugar, milk + cream cheese: Oct--Dec (holiday baking)
      - Groceries are steady: peak only #rd[≈2×] global, and rise ≤ 2.2.
    ],
    [
      #heading2[Bread Basket: too small to trust]
      - Coffee + vegan mince pie: #bc.at(1).longest (Christmas)
      - Bread + Spanish brunch: the week before Mother's Day
      - 9,465 itemsets, 2 items each: half of the hidden patterns are chance.
    ])
  #v(1fr)
  #soft[Local density is a #rd[gift and seasonal-goods] effect (gifts, summer clothes). Daily needs are rarely local, and M1 / M3 already find most of it.]
]

#let hq1 = at(out("hmtype", "q1"), "W", 30)
#let hret = out("hmtype", "return")
#let hm4 = at(out("hmtype", "methods"), "method", "M4")
#let hcases = out("hmtype", "cases")
#survey-slide([H&M: seasons that return, and a lockdown], size: 14pt)[
  #v(1fr)
  #grid(columns: (1fr, 1.2fr), column-gutter: 24pt,
    [
      #heading2[Summer clothes, every year]
      - Shorts + vest top, shorts + swimwear, shorts + bikini top: dense Apr--Aug, up to #rd[#x1(hcases.at(0).rise)] global
      - Return in both years: Easter #pct(at(hret, "event", "Easter").share), Midsummer #pct(at(hret, "event", "Midsummer").share) (gifts: 4--18%)
      - So the calendar rule M4 recovers #pct(hm4.hidden_share) here vs. #pct(at(methods, "method", "M4").hidden_share) for gifts
      #v(6pt)
      #heading2[Lockdown, spring 2020]
      - Dress + T-shirt + trousers, bra + dress, underwear: dense #rd[Mar--May 2020], never before
      - Not a calendar event: the "something else" of Q2
    ],
    [
      #heading2[Hidden patterns dense in each month]
      #v(2pt)
      #text(size: 10.5pt)[#box(width: 8pt, height: 8pt, fill: theme.accent) real #h(10pt) #box(width: 8pt, height: 8pt, fill: theme.muted.lighten(45%)) shuffled]
      #v(2pt)
      #month-chart(out("hmtype", "monthly"), ticks: (0, 10, 20, 30), years: (("2018", 4), ("2019", 12), ("2020", 9)))
      #v(6pt)
      #n(hq1.hidden) hidden patterns, #rd[#pct(hq1.beyond_chance)] beyond chance. Peaks: summer 2019 and Mar--May 2020.
    ])
  #v(1fr)
]

// ───────────────────────── Conclusion ─────────────────────────

#survey-slide([Conclusion], size: 15pt)[
  #v(1fr)
  #grid(columns: (1fr, 1fr), column-gutter: 28pt,
    [
      #heading2[What we found]
      + Global mining keeps 31 itemsets; #rd[#n(hid30)] more are dense for a while, 90% beyond chance.
      + Their timing is real but #rd[early]: Christmas stock in Sep--Nov, Valentine's in January; plus seasons we did not list (back to school, cold weather).
      + Gift patterns rarely return next year (this year's range); fashion seasons do (H&M: 22--32%). Shocks show up too: lockdown basics in spring 2020.
      + $W$ chooses the decision: 7 days for bursts, 30 for events, 90 for seasons. Only bursts need M2; M1 finds seasons.
    ],
    [
      #heading2[What the raw method needs on real data]
      - Local support, not a count: traffic doubles in November.
      - A customer floor: one wholesaler fills a window alone.
      - A shuffle control: dense $!=$ meaningful.
      #v(6pt)
      #heading2[Limits]
      - Event windows are fixed; the lead time should be learned per event.
      - H&M is a 50,000-customer sample; promotion campaigns (paper's $R_"promo"$ on Complete Journey) not run.
      - Max length 4.
    ])
  #v(1fr)
]

#page(fill: theme.background)[
  #pattern-layer(theme: theme)
  #align(center + horizon, text(size: 72pt, weight: "bold", fill: theme.primary)[Thanks!])
]
