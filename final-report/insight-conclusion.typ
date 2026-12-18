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


// ── Extra insights + revised conclusions (page-9 extension data in analysis/out/overview/) ──
#let ov(f) = csv("../analysis/out/overview/" + f + ".csv", row-type: dictionary)
#let bursts = ov("bursts")
#let shuf = ov("shuffle_all_summary")
#let B(ds) = at(bursts, "dataset", ds)
#let S(ds, g) = shuf.find(r => r.dataset == ds and r.group.starts-with(g))
#let only = at(methods, "method", "Only M2")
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

#survey-slide([Extra insights], subtitle: [What the three answers mean for a shop, and for whoever mines one], size: 12pt)[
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
      - Median rise vs Only M2: gifts #x1(B("Online Retail II").rise_median) → #pct(B("Online Retail II").at("Only M2")), H&M #x1(B("H&M").rise_median) → #pct(B("H&M").at("Only M2")), grocery #x1(B("Complete Journey").rise_median) → #pct(B("Complete Journey").at("Only M2")).
      - Grocery: #pct(B("Complete Journey").near_threshold) of hidden patterns only wobble around ρ.
      - Beyond chance over 20 shuffles: Sandwich #pct(S("Sandwich Analytics", "hidden").beyond_chance) (#pct(S("Sandwich Analytics", "hidden").lo)–#pct(S("Sandwich Analytics", "hidden").hi)), bakery only #pct(S("Bread Basket", "hidden").beyond_chance) (#pct(S("Bread Basket", "hidden").lo)–#pct(S("Bread Basket", "hidden").hi)).
    ], [Look at the rise to see if M2 is worth it, and shuffle the dates to see if its results can be trusted.]),
  )
]

#survey-slide([Conclusions], size: 16pt)[
  #v(1fr)
  #set list(spacing: 0.95em)
  - M0 found #n(R.m0) itemsets, and our sliding window found #rd[#n(hid30)] more that were frequent only for a while.
  - Of those extra itemsets, #rd(pct(q1W(30).beyond_chance)) were beyond chance (#pct(S("Online Retail II", "hidden").lo)–#pct(S("Online Retail II", "hidden").hi) over 20 shuffles) and #rd(pct(only.hidden_share)) showed up only with M2.
  - Patterns showed up #rd[early]: Christmas items were dense mainly from September through November, heart-themed items in January. Most did not repeat the next year (#pct(calc.min(..retshares))–#pct(calc.max(..retshares))).
  - $W = 7$ days caught bursts, a month-long window caught events, and $W = 90$ days caught seasons.
  - We measured support within each window, required at least 5 distinct customers, and used shuffled dates to check for chance.
  - M2 pays off where demand #rd[jumps] (median rise ≥ 2) and the data is large: gifts, seasonal clothes, a changing menu. In grocery, #pct(B("Complete Journey").near_threshold) of "hidden" patterns only wobble around ρ, and the bakery is too small to trust.
  #v(1fr)
]
