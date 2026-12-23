// eng-grid: src/engine.typ
// Core irregular-grid layout engine for dense engineering datasheets.
//
// Architecture:
//   1. Declarative constructors (`header-block`, `section`, `matrix-section`,
//      `row`, `subrow`, `split`, `cell`, `note-rows`, `matrix-row`,
//      `revision-block`, `rails`) return pure dictionary AST nodes.
//   2. Pass 1 (`_number-items` / `_balance-rails`) walks the AST functionally
//      to assign sequential line numbers (supporting `rowspan > 1` and
//      unnumbered sub-headers) and balance Left/Right rail track counts.
//   3. Pass 2 (`_render-unified-table`) emits one native Typst 0.12+ `table`
//      per band/rail with exact fixed `row-height` tracks and single-owner
//      strokes so outer borders and internal split dividers never double.

#import "helpers.typ": (
  fit-cell,
  format-value,
  is-empty,
  lookup,
  resolve-value-unit,
  safe-text,
)

// ============================================================================
// 1. Theme & Preset Resolution
// ============================================================================

#let default-theme = (
  style: "grid", // "grid" (full-cell borders) | "classic-isa" (underline blanks)
  paper: "a4",
  margin: (x: 9mm, top: 8mm, bottom: 9.5mm),
  font: "Liberation Sans",
  font-size: 6.4pt,
  label-size: 6.1pt,
  strip-size: 5.7pt,
  num-size: 5.8pt,
  header-size: 6.2pt,
  title-size: 10.5pt,
  subtitle-size: 7.0pt,
  footnote-size: 5.7pt,
  row-height: 4.2mm,
  header-row-height: 3.9mm,
  num-width: 6.2mm,
  strip-width: 5.2mm,
  label-width: 39%,
  cell-pad-x: 1.3mm,
  outer-stroke: 0.85pt + black,
  section-stroke: 0.65pt + black,
  inner-stroke: 0.4pt + luma(60),
  row-stroke: 0.3pt + luma(125),
  underline-stroke: 0.4pt + luma(55),
  label-fill: black,
  value-fill: black,
  value-italic: true,
  header-fill: luma(242),
  strip-fill: none,
  shrink: true,
  min-shrink-size: 4.2pt,
  bool-labels: ("Yes", "No"),
)

/// Merge preset and user overrides into a complete theme dictionary.
#let resolve-theme(style: auto, theme: (:)) = {
  let merged = default-theme
  let target-style = if style != auto {
    style
  } else if "style" in theme {
    theme.style
  } else {
    default-theme.style
  }
  merged.insert("style", target-style)
  if target-style == "classic-isa" {
    merged.insert("header-fill", luma(248))
  }
  for (k, v) in theme {
    merged.insert(k, v)
  }
  merged
}

// ============================================================================
// 2. Declarative AST Constructors
// ============================================================================

/// Sub-cell inside a horizontal `split(...)` row.
/// Accepts optional positional `(label)` or `(label, value)` plus named args.
#let cell(
  ..pos,
  label: none,
  value: none,
  key: none,
  unit: none,
  unit-key: none,
  width: 1fr,
  align: left,
  shrink: auto,
  prefix: none,
  label-width: auto,
  fill: none,
  bold: false,
) = {
  let args = pos.pos()
  let eff-label = if args.len() >= 1 and label == none { args.at(0) } else { label }
  let eff-value = if args.len() >= 2 and value == none { args.at(1) } else { value }
  (
    kind: "cell",
    label: eff-label,
    value: eff-value,
    key: key,
    unit: unit,
    unit-key: unit-key,
    width: width,
    align: align,
    shrink: shrink,
    prefix: prefix,
    label-width: label-width,
    fill: fill,
    bold: bold,
  )
}

/// Normalize a raw value passed into `split(...)` into a `cell` dictionary.
#let _norm-cell(item) = {
  if type(item) == dictionary and item.at("kind", default: none) == "cell" {
    item
  } else if type(item) == dictionary {
    cell(
      label: item.at("label", default: none),
      value: item.at("value", default: none),
      key: item.at("key", default: none),
      unit: item.at("unit", default: none),
      unit-key: item.at("unit-key", default: none),
      width: item.at("width", default: 1fr),
      align: item.at("align", default: left),
      shrink: item.at("shrink", default: auto),
      prefix: item.at("prefix", default: none),
      label-width: item.at("label-width", default: auto),
      fill: item.at("fill", default: none),
      bold: item.at("bold", default: false),
    )
  } else {
    cell(label: item)
  }
}

/// Horizontal sub-column split row (e.g., `Size | ANSI Class | Rating`,
/// `Filter | Gauges`, `In | Out`) rendered with flush internal vertical
/// dividers and zero doubled outer borders.
#let split(..cells, rowspan: 1, numbered: true, number: none) = {
  let raw = cells.pos()
  let items = if raw.len() == 1 and type(raw.at(0)) == array {
    raw.at(0).map(_norm-cell)
  } else {
    raw.map(_norm-cell)
  }
  (
    kind: "split",
    cells: items,
    rowspan: calc.max(1, rowspan),
    numbered: numbered,
    number: number,
  )
}

/// Sub-row entry used inside a paired `row(..., subrows: (...))` block
/// (e.g., `In` / `Out` or `Max` / `Min` spanning two sequential numbered lines).
#let subrow(
  label,
  ..rest,
  value: none,
  key: none,
  unit: none,
  unit-key: none,
  shrink: auto,
  label-width: 9mm,
  align: left,
) = {
  let pos = rest.pos()
  let eff-value = if pos.len() >= 1 and value == none { pos.at(0) } else { value }
  (
    kind: "subrow",
    label: label,
    value: eff-value,
    key: key,
    unit: unit,
    unit-key: unit-key,
    shrink: shrink,
    label-width: label-width,
    align: align,
  )
}

#let _norm-subrow(item) = {
  if type(item) == dictionary and item.at("kind", default: none) == "subrow" {
    item
  } else if type(item) == dictionary {
    subrow(
      item.at("label", default: none),
      value: item.at("value", default: none),
      key: item.at("key", default: none),
      unit: item.at("unit", default: none),
      unit-key: item.at("unit-key", default: none),
      shrink: item.at("shrink", default: auto),
      label-width: item.at("label-width", default: 9mm),
      align: item.at("align", default: left),
    )
  } else {
    subrow(item)
  }
}

/// Standard key-value datasheet row (also supports blank templates, automatic
/// data lookup, `prefix: "*"` vendor-supplied markers, and `rowspan > 1`
/// paired `subrows`).
#let row(
  label,
  ..rest,
  value: none,
  key: none,
  unit: none,
  unit-key: none,
  rowspan: 1,
  shrink: auto,
  prefix: none,
  numbered: true,
  number: none,
  label-width: auto,
  subrows: none,
  align: left,
  fill: none,
  bold-label: false,
) = {
  let pos = rest.pos()
  let eff-value = if pos.len() >= 1 and value == none { pos.at(0) } else { value }
  let norm-subrows = if subrows != none { subrows.map(_norm-subrow) } else { none }
  let eff-span = if norm-subrows != none {
    calc.max(rowspan, norm-subrows.len())
  } else {
    calc.max(1, rowspan)
  }
  (
    kind: "row",
    label: label,
    value: eff-value,
    key: key,
    unit: unit,
    unit-key: unit-key,
    rowspan: eff-span,
    shrink: shrink,
    prefix: prefix,
    numbered: numbered,
    number: number,
    label-width: label-width,
    subrows: norm-subrows,
    align: align,
    fill: fill,
    bold-label: bold-label,
  )
}

/// Generates `count` sequential ruled note rows inside a section.
/// Bound data at `key` may be an array of strings or a newline-separated string.
#let note-rows(
  count,
  title: none,
  key: none,
  lines: (),
  shrink: auto,
  numbered: true,
) = {
  (
    kind: "note-group",
    count: calc.max(1, count),
    title: title,
    key: key,
    lines: lines,
    shrink: shrink,
    numbered: numbered,
  )
}

/// Multi-column process-data row for use inside `matrix-section(...)`.
#let matrix-row(
  label,
  unit: none,
  unit-key: none,
  values: (),
  keys: (),
  prefix: none,
  numbered: true,
  number: none,
  header: false,
  shrink: auto,
  align: center,
) = {
  (
    kind: "matrix-row",
    label: label,
    unit: unit,
    unit-key: unit-key,
    values: values,
    keys: keys,
    prefix: prefix,
    numbered: if header { false } else { numbered },
    number: number,
    header: header,
    rowspan: 1,
    shrink: shrink,
    align: align,
  )
}

/// Flatten nested arrays and expand `note-group` entries into concrete row nodes
/// given the active `data` dictionary.
#let _expand-rows(rows, data) = {
  let out = ()
  for item in rows {
    if item == none {
      continue
    }
    if type(item) == array {
      for sub in _expand-rows(item, data) {
        out.push(sub)
      }
    } else if type(item) == dictionary and item.at("kind", default: none) == "note-group" {
      let bound = if item.key != none { lookup(data, item.key, default: none) } else { none }
      let resolved-lines = if type(bound) == array {
        bound
      } else if type(bound) == str {
        bound.split("\n")
      } else {
        item.lines
      }
      for i in range(item.count) {
        let line-val = if i < resolved-lines.len() { resolved-lines.at(i) } else { none }
        out.push((
          kind: "note-line",
          title: if i == 0 { item.title } else { none },
          value: line-val,
          rowspan: 1,
          shrink: item.shrink,
          numbered: item.numbered,
          number: none,
        ))
      }
    } else {
      out.push(item)
    }
  }
  out
}

/// Section wrapper that automatically computes `rowspan` from its rows and
/// renders a centered `-90deg` rotated vertical side label (`reflow: true`).
/// Pass `label: none` to omit the vertical strip and span full content width.
#let section(label, rows, label-width: auto, strip-fill: auto) = {
  (
    kind: "section",
    label: label,
    rows: rows,
    label-width: label-width,
    strip-fill: strip-fill,
  )
}

/// Full-width tabular section (e.g., `SERVICE CONDITIONS`) with aligned
/// multi-column headers and optional `top-rows` spanning above the rotated label.
#let matrix-section(
  label,
  columns: (),
  headers: (),
  rows: (),
  top-rows: (),
  strip-fill: auto,
) = {
  (
    kind: "matrix-section",
    label: label,
    columns: columns,
    headers: headers,
    rows: rows,
    top-rows: top-rows,
    strip-fill: strip-fill,
  )
}

/// Revision history block occupying an exact integer multiple of `row-height`
/// (1 header row + `rows - 1` revision entries). When placed at the bottom of
/// a shorter rail under `rails(..., balance: true)`, extra blank rows are
/// automatically appended to lock the left and right rail bottom edges flush.
#let revision-block(
  rows: 4,
  columns: ("Rev", "Date", "By", "Chk'd", "App."),
  widths: (12%, 22%, 22%, 22%, 22%),
  key: "revisions",
  data: none,
  header-fill: auto,
) = {
  (
    kind: "revision-block",
    rows: calc.max(2, rows),
    columns: columns,
    widths: widths,
    key: key,
    data: data,
    header-fill: header-fill,
  )
}

/// Dual-column locked rail container.
/// - `balance: true` automatically equalizes left/right track counts so the
///   bottom edges of both rails align to the exact sub-millimeter.
/// - `balance-mode: "revision"` expands a trailing `revision-block` on the
///   shorter rail; `"filler"` inserts unnumbered whitespace above/below instead.
#let rails(
  left: (),
  right: (),
  ratio: (1fr, 1fr),
  balance: true,
  balance-mode: "revision",
) = {
  (
    kind: "rails",
    left: left,
    right: right,
    ratio: ratio,
    balance: balance,
    balance-mode: balance-mode,
  )
}

/// Unnumbered header metadata block placed at the top of the datasheet frame.
/// - `left`: Optional content for a left box (e.g., sheet title/emblem/blank).
/// - `columns`: Array of column definitions, where each column is an array of
///   field dicts `(label: "...", key: "...", value: ..., unit: ..., boxed: false)`.
#let header-block(
  left: none,
  left-width: 24%,
  columns: (),
  rows: auto,
  row-height: auto,
  label-width: 18mm,
  fill: none,
) = {
  (
    kind: "header-block",
    left: left,
    left-width: left-width,
    columns: columns,
    rows: rows,
    row-height: row-height,
    label-width: label-width,
    fill: fill,
  )
}

// ============================================================================
// 3. Pass 1: Pure Functional Numbering & Rail Track Balancing
// ============================================================================

/// Assign sequential line numbers to an array of row dicts.
/// Returns `(rows: ..., next-line: int, tracks: int)`.
#let _number-rows(rows, start-line) = {
  let cur = start-line
  let tracks = 0
  let out = ()
  for r in rows {
    let span = r.at("rowspan", default: 1)
    let is-num = r.at("numbered", default: true)
    let explicit = r.at("number", default: none)
    let nums = ()
    if is-num {
      if explicit != none {
        if type(explicit) == array {
          nums = explicit
        } else {
          nums = (explicit,)
          for i in range(1, span) {
            nums.push(none)
          }
        }
      } else {
        for _ in range(span) {
          nums.push(cur)
          cur += 1
        }
      }
    } else {
      for _ in range(span) {
        nums.push(none)
      }
    }
    let tagged = r
    tagged.insert("_nums", nums)
    out.push(tagged)
    tracks += span
  }
  (rows: out, next-line: cur, tracks: tracks)
}

/// Expand and number a list of section / matrix-section / revision-block items.
/// Returns `(items: ..., next-line: int, tracks: int)`.
#let _prepare-items(items, data, start-line) = {
  let cur = start-line
  let total-tracks = 0
  let out = ()

  for item in items {
    if item == none {
      continue
    }
    let kind = item.at("kind", default: "")

    if kind == "section" {
      let expanded = _expand-rows(item.rows, data)
      let res = _number-rows(expanded, cur)
      cur = res.next-line
      total-tracks += res.tracks
      let tagged = item
      tagged.insert("_rows", res.rows)
      tagged.insert("_tracks", res.tracks)
      out.push(tagged)
    } else if kind == "matrix-section" {
      let exp-top = _expand-rows(item.top-rows, data)
      let top-res = _number-rows(exp-top, cur)
      cur = top-res.next-line

      let exp-body = _expand-rows(item.rows, data)
      let body-res = _number-rows(exp-body, cur)
      cur = body-res.next-line

      let hdr-tracks = if item.headers.len() > 0 { 1 } else { 0 }
      let sec-tracks = top-res.tracks + hdr-tracks + body-res.tracks
      total-tracks += sec-tracks

      let tagged = item
      tagged.insert("_top-rows", top-res.rows)
      tagged.insert("_top-tracks", top-res.tracks)
      tagged.insert("_body-rows", body-res.rows)
      tagged.insert("_body-tracks", body-res.tracks + hdr-tracks)
      tagged.insert("_tracks", sec-tracks)
      out.push(tagged)
    } else if kind == "revision-block" {
      total-tracks += item.rows
      let tagged = item
      tagged.insert("_tracks", item.rows)
      out.push(tagged)
    } else if kind == "filler" {
      total-tracks += item.rows
      let tagged = item
      tagged.insert("_tracks", item.rows)
      out.push(tagged)
    }
  }

  (items: out, next-line: cur, tracks: total-tracks)
}

/// Pad the shorter rail by `delta` tracks according to `balance-mode`.
#let _pad-rail(items, delta, balance-mode) = {
  if delta <= 0 {
    return items
  }
  if items.len() > 0 and balance-mode == "revision" {
    let last-idx = items.len() - 1
    let last = items.at(last-idx)
    if last.at("kind", default: "") == "revision-block" {
      let updated = last
      updated.insert("rows", last.rows + delta)
      updated.insert("_tracks", last._tracks + delta)
      let copy = items
      copy.at(last-idx) = updated
      return copy
    }
  }
  // Insert unnumbered blank filler before a trailing revision-block (if any),
  // or at the bottom of the rail, so bottom borders lock flush.
  let filler = (kind: "filler", rows: delta, _tracks: delta)
  if items.len() > 0 and items.last().at("kind", default: "") == "revision-block" {
    let prefix = items.slice(0, items.len() - 1)
    prefix.push(filler)
    prefix.push(items.last())
    prefix
  } else {
    let copy = items
    copy.push(filler)
    copy
  }
}

// ============================================================================
// 4. Pass 2: Cell Content & Unified Native Table Renderers
// ============================================================================

/// Render a rotated vertical section label (`-90deg`, `reflow: true`) with
/// automatic `measure()` font shrinking when the section has very few rows,
/// guaranteeing the strip never inflates the locked rail height.
#let _render-vertical-label(label, tracks, theme) = {
  if is-empty(label) {
    return []
  }
  let avail-h = tracks * theme.row-height - 1.4mm
  let label-content = safe-text(label)
  context {
    let base = theme.strip-size
    let min-sz = 3.8pt
    let natural = measure(box(text(size: base, weight: "bold", label-content))).width
    let chosen = base
    if avail-h > 0pt and natural > avail-h and natural > 0pt {
      chosen = calc.max(min-sz, base * (avail-h / natural) * 0.94)
      for _ in range(3) {
        let w = measure(box(text(size: chosen, weight: "bold", label-content))).width
        if w <= avail-h or chosen <= min-sz {
          break
        }
        chosen = calc.max(min-sz, chosen - 0.2pt)
      }
    }
    rotate(
      -90deg,
      reflow: true,
      box(text(
        size: chosen,
        weight: "bold",
        fill: theme.label-fill,
        tracking: 0.2pt,
        label-content,
      )),
    )
  }
}

/// Format an upright label with an optional leading marker (e.g., `prefix: "*"`
/// for vendor-supplied fields, rendered safely without markup interpretation).
#let _render-label(label, prefix: none, bold: false, theme: default-theme) = {
  let weight = if bold { "bold" } else { "regular" }
  let body = if prefix != none {
    text(size: theme.label-size, weight: "bold", fill: theme.label-fill, safe-text(prefix)) + [ ] + text(
      size: theme.label-size,
      weight: weight,
      fill: theme.label-fill,
      safe-text(label),
    )
  } else {
    text(size: theme.label-size, weight: weight, fill: theme.label-fill, safe-text(label))
  }
  body
}

/// Resolve effective `shrink` boolean for a row/cell.
#let _use-shrink(flag, theme) = {
  if flag == auto { theme.shrink } else { flag }
}

/// Render a formatted bound value inside a fixed-height `fit-cell` container,
/// applying classic-ISA bottom underline styling when `theme.style == "classic-isa"`.
#let _render-value-box(
  val-content,
  height: 4.2mm,
  align-x: left,
  shrink-on: true,
  theme: default-theme,
  underline-override: auto,
) = {
  let draw-underline = if underline-override != auto {
    underline-override
  } else {
    theme.style == "classic-isa"
  }
  let inner = fit-cell(
    val-content,
    min-size: theme.min-shrink-size,
    align-x: align-x,
    align-y: horizon,
    height: height,
    enabled: shrink-on,
  )
  if draw-underline {
    // Classic ISA underline sits cleanly inset from the bottom edge of the track.
    box(
      width: 100%,
      height: height,
      inset: (x: theme.cell-pad-x, bottom: 0.55mm),
      box(
        width: 100%,
        height: 100%,
        stroke: (bottom: theme.underline-stroke),
        inset: (bottom: 0.2mm),
        inner,
      ),
    )
  } else {
    box(
      width: 100%,
      height: height,
      inset: (x: theme.cell-pad-x),
      inner,
    )
  }
}

/// Render the Col-2 body for a standard `row(...)` (single-track or paired `subrows`).
#let _render-standard-row(r, data, section-label-width, theme) = {
  let h = r.rowspan * theme.row-height
  let lw = if r.label-width != auto {
    r.label-width
  } else if section-label-width != auto {
    section-label-width
  } else {
    theme.label-width
  }
  let is-grid = theme.style == "grid"
  let lbl = _render-label(r.label, prefix: r.prefix, bold: r.bold-label, theme: theme)

  // Case A: Paired stacked sub-rows (e.g., `In`/`Out` or `Max`/`Min` across rowspan >= 2).
  if r.subrows != none {
    let sub-count = r.subrows.len()
    let sub-h = h / sub-count
    let right-grid = grid(
      columns: (1fr,),
      rows: range(sub-count).map(_ => sub-h),
      // Flush internal horizontal dividers only (`y > 0`), zero doubled outer borders.
      stroke: (x, y) => (
        top: if y > 0 and is-grid { theme.row-stroke } else { none },
        bottom: none,
        left: none,
        right: none,
      ),
      ..r.subrows.map(sr => {
        let res = resolve-value-unit(
          data,
          value: sr.value,
          key: sr.key,
          unit: sr.unit,
          unit-key: sr.unit-key,
        )
        let formatted = format-value(
          res.value,
          unit: res.unit,
          italic: theme.value-italic,
          fill: theme.value-fill,
          unit-fill: theme.label-fill,
          bool-labels: theme.bool-labels,
        )
        let sr-lbl = _render-label(sr.label, theme: theme)
        let sr-lw = sr.label-width
        grid(
          columns: (sr-lw, 1fr),
          rows: (sub-h,),
          stroke: (x, y) => (
            left: if x > 0 and is-grid { theme.row-stroke } else { none },
            right: none,
            top: none,
            bottom: none,
          ),
          box(
            width: 100%,
            height: sub-h,
            inset: (x: 1.0mm),
            fit-cell(
              sr-lbl,
              min-size: theme.min-shrink-size,
              align-x: left,
              align-y: horizon,
              height: sub-h,
              enabled: true,
            ),
          ),
          _render-value-box(
            formatted,
            height: sub-h,
            align-x: sr.align,
            shrink-on: _use-shrink(sr.shrink, theme),
            theme: theme,
          ),
        )
      }),
    )

    return grid(
      columns: (lw, 1fr),
      rows: (h,),
      stroke: (x, y) => (
        left: if x > 0 { theme.inner-stroke } else { none },
        right: none,
        top: none,
        bottom: none,
      ),
      box(
        width: 100%,
        height: h,
        inset: (x: theme.cell-pad-x),
        fit-cell(
          lbl,
          min-size: theme.min-shrink-size,
          align-x: left,
          align-y: horizon,
          height: h,
          enabled: true,
          allow-wrap: r.rowspan > 1,
        ),
      ),
      right-grid,
    )
  }

  // Case B: Standard single (or multi-track) label | value row.
  let res = resolve-value-unit(
    data,
    value: r.value,
    key: r.key,
    unit: r.unit,
    unit-key: r.unit-key,
  )
  let formatted = format-value(
    res.value,
    unit: res.unit,
    italic: theme.value-italic,
    fill: theme.value-fill,
    unit-fill: theme.label-fill,
    bool-labels: theme.bool-labels,
  )

  grid(
    columns: (lw, 1fr),
    rows: (h,),
    // In `grid` preset, draw a crisp internal vertical separator between label & value.
    // In `classic-isa` preset, leave open label whitespace + underline under value.
    stroke: (x, y) => (
      left: if x > 0 and is-grid { theme.row-stroke } else { none },
      right: none,
      top: none,
      bottom: none,
    ),
    fill: r.fill,
    box(
      width: 100%,
      height: h,
      inset: (x: theme.cell-pad-x),
      fit-cell(
        lbl,
        min-size: theme.min-shrink-size,
        align-x: left,
        align-y: horizon,
        height: h,
        enabled: true,
        allow-wrap: r.rowspan > 1,
      ),
    ),
    _render-value-box(
      formatted,
      height: h,
      align-x: r.align,
      shrink-on: _use-shrink(r.shrink, theme),
      theme: theme,
    ),
  )
}

/// Render the Col-2 body for a horizontal `split(..cells)` row.
/// Uses an inner native `grid` with `left: if x > 0 { theme.inner-stroke } else { none }`
/// and all outer edges `none`, producing flush internal vertical dividers with
/// zero doubled outer borders.
#let _render-split-row(r, data, theme) = {
  let h = r.rowspan * theme.row-height
  let cells = r.cells
  let is-grid = theme.style == "grid"

  grid(
    columns: cells.map(c => c.width),
    rows: (h,),
    // Single-owner vertical dividers strictly between adjacent sub-cells (`x > 0`).
    stroke: (x, y) => (
      left: if x > 0 { theme.inner-stroke } else { none },
      right: none,
      top: none,
      bottom: none,
    ),
    ..cells.map(c => {
      let has-label = not is-empty(c.label)
      let res = resolve-value-unit(
        data,
        value: c.value,
        key: c.key,
        unit: c.unit,
        unit-key: c.unit-key,
      )
      let formatted = format-value(
        res.value,
        unit: res.unit,
        italic: theme.value-italic,
        fill: theme.value-fill,
        unit-fill: theme.label-fill,
        bool-labels: theme.bool-labels,
      )
      let has-value-slot = (c.key != none) or (not is-empty(c.value)) or (not has-label)

      if has-label and has-value-slot {
        let lbl = _render-label(c.label, prefix: c.prefix, bold: c.bold, theme: theme)
        let lw = if c.label-width != auto { c.label-width } else { auto }
        grid(
          columns: (lw, 1fr),
          rows: (h,),
          fill: c.fill,
          stroke: (x, y) => (
            left: if x > 0 and is-grid { theme.row-stroke } else { none },
            right: none,
            top: none,
            bottom: none,
          ),
          box(
            height: h,
            inset: (x: 1.0mm),
            align(left + horizon, box(lbl)),
          ),
          _render-value-box(
            formatted,
            height: h,
            align-x: c.align,
            shrink-on: _use-shrink(c.shrink, theme),
            theme: theme,
          ),
        )
      } else if has-label {
        box(
          width: 100%,
          height: h,
          fill: c.fill,
          inset: (x: theme.cell-pad-x),
          fit-cell(
            _render-label(c.label, prefix: c.prefix, bold: c.bold, theme: theme),
            min-size: theme.min-shrink-size,
            align-x: c.align,
            align-y: horizon,
            height: h,
            enabled: _use-shrink(c.shrink, theme),
          ),
        )
      } else {
        box(
          width: 100%,
          height: h,
          fill: c.fill,
          _render-value-box(
            formatted,
            height: h,
            align-x: c.align,
            shrink-on: _use-shrink(c.shrink, theme),
            theme: theme,
          ),
        )
      }
    }),
  )
}

/// Render a ruled note line inside `note-rows(...)`.
#let _render-note-line(r, theme) = {
  let h = theme.row-height
  let val = format-value(
    r.value,
    italic: theme.value-italic,
    fill: theme.value-fill,
    bool-labels: theme.bool-labels,
  )
  let body = if not is-empty(r.title) {
    text(size: theme.label-size, weight: "bold", fill: theme.label-fill, safe-text(r.title)) + (
      if val != [] { [ ] + val } else { [] }
    )
  } else {
    val
  }
  _render-value-box(
    body,
    height: h,
    align-x: left,
    shrink-on: _use-shrink(r.shrink, theme),
    theme: theme,
    underline-override: theme.style == "classic-isa",
  )
}

/// Render a multi-column `matrix-row(...)` aligned to a shared `col-widths` tuple.
#let _render-matrix-row(r, col-widths, data, theme) = {
  let h = r.at("rowspan", default: 1) * theme.row-height
  let num-cols = col-widths.len()
  let num-data-cols = calc.max(0, num-cols - 2)

  // Resolve unit cell (Col 1 of the matrix).
  let resolved-unit = if r.unit-key != none {
    let du = lookup(data, r.unit-key, default: none)
    if not is-empty(du) { du } else { r.unit }
  } else {
    r.unit
  }

  let sub-cells = ()
  // Col 0: Parameter label
  sub-cells.push(
    box(
      width: 100%,
      height: h,
      inset: (x: theme.cell-pad-x),
      fit-cell(
        _render-label(r.label, prefix: r.prefix, bold: r.header, theme: theme),
        min-size: theme.min-shrink-size,
        align-x: left,
        align-y: horizon,
        height: h,
        enabled: true,
      ),
    ),
  )
  // Col 1: Units
  sub-cells.push(
    box(
      width: 100%,
      height: h,
      inset: (x: 0.8mm),
      fit-cell(
        text(
          size: theme.label-size,
          weight: if r.header { "bold" } else { "regular" },
          fill: theme.label-fill,
          safe-text(resolved-unit),
        ),
        min-size: theme.min-shrink-size,
        align-x: center,
        align-y: horizon,
        height: h,
        enabled: true,
      ),
    ),
  )
  // Cols 2..N: Operating-case data values
  for i in range(num-data-cols) {
    let k = if i < r.keys.len() { r.keys.at(i) } else { none }
    let v = if i < r.values.len() { r.values.at(i) } else { none }
    let res = resolve-value-unit(data, value: v, key: k)
    let formatted = format-value(
      res.value,
      unit: res.unit,
      italic: if r.header { false } else { theme.value-italic },
      fill: if r.header { theme.label-fill } else { theme.value-fill },
      unit-fill: theme.label-fill,
      bool-labels: theme.bool-labels,
    )
    sub-cells.push(
      box(
        width: 100%,
        height: h,
        inset: (x: 0.9mm),
        fit-cell(
          if r.header { text(weight: "bold", formatted) } else { formatted },
          min-size: theme.min-shrink-size,
          align-x: r.align,
          align-y: horizon,
          height: h,
          enabled: _use-shrink(r.shrink, theme),
        ),
      ),
    )
  }

  grid(
    columns: col-widths,
    rows: (h,),
    fill: if r.header { theme.header-fill } else { none },
    // Flush internal column lines across all matrix rows; zero outer stroke doubling.
    stroke: (x, y) => (
      left: if x > 0 { theme.inner-stroke } else { none },
      right: none,
      top: none,
      bottom: none,
    ),
    ..sub-cells,
  )
}

/// Render a `revision-block(...)` spanning exact `rev.rows * theme.row-height`
/// inside the 3-column rail table (colspan: 3, inset: 0pt).
#let _render-revision-block(rev, data, theme) = {
  let n-rows = rev.rows
  let n-cols = rev.columns.len()
  let h = theme.row-height
  let hdr-fill = if rev.header-fill != auto { rev.header-fill } else { theme.header-fill }

  let raw-entries = if rev.data != none {
    rev.data
  } else if rev.key != none {
    lookup(data, rev.key, default: ())
  } else {
    ()
  }
  let entries = if type(raw-entries) == array { raw-entries } else { () }

  let grid-cells = ()
  // Row 0: Revision column headers
  for col-name in rev.columns {
    grid-cells.push(
      grid.cell(
        fill: hdr-fill,
        box(
          width: 100%,
          height: h,
          inset: (x: 0.8mm),
          fit-cell(
            text(size: theme.label-size, weight: "bold", fill: theme.label-fill, safe-text(col-name)),
            min-size: theme.min-shrink-size,
            align-x: center,
            align-y: horizon,
            height: h,
            enabled: true,
          ),
        ),
      ),
    )
  }

  // Rows 1..(n-rows - 1): Revision records (padded with blank rows as needed)
  for r-idx in range(n-rows - 1) {
    let entry = if r-idx < entries.len() { entries.at(r-idx) } else { none }
    for c-idx in range(n-cols) {
      let cell-val = if type(entry) == array {
        if c-idx < entry.len() { entry.at(c-idx) } else { none }
      } else if type(entry) == dictionary {
        let cname = rev.columns.at(c-idx)
        let lower-key = lower(cname).replace("'", "").replace(".", "")
        if cname in entry {
          entry.at(cname)
        } else if lower-key in entry {
          entry.at(lower-key)
        } else {
          none
        }
      } else {
        none
      }

      grid-cells.push(
        box(
          width: 100%,
          height: h,
          inset: (x: 0.8mm),
          fit-cell(
            format-value(
              cell-val,
              italic: theme.value-italic,
              fill: theme.value-fill,
              bool-labels: theme.bool-labels,
            ),
            min-size: theme.min-shrink-size,
            align-x: center,
            align-y: horizon,
            height: h,
            enabled: theme.shrink,
          ),
        ),
      )
    }
  }

  grid(
    columns: rev.widths,
    rows: range(n-rows).map(_ => h),
    // Outer edges owned by enclosing rail table; draw strictly internal dividers.
    stroke: (x, y) => (
      left: if x > 0 { theme.inner-stroke } else { none },
      top: if y == 1 { theme.inner-stroke } else if y > 1 { theme.row-stroke } else { none },
      right: none,
      bottom: none,
    ),
    ..grid-cells,
  )
}

/// Dispatch rendering for any row AST node inside Col 2 (or Col 1..2).
#let _render-row-body(r, data, section-label-width, matrix-cols, theme) = {
  let kind = r.at("kind", default: "row")
  if kind == "split" {
    _render-split-row(r, data, theme)
  } else if kind == "note-line" {
    _render-note-line(r, theme)
  } else if kind == "matrix-row" {
    _render-matrix-row(r, matrix-cols, data, theme)
  } else {
    _render-standard-row(r, data, section-label-width, theme)
  }
}

/// Render a list of prepared sections/matrix-sections/revision-blocks/fillers
/// into ONE unified native Typst 0.12+ 3-column `table` with strictly fixed
/// `theme.row-height` tracks and zero doubled strokes.
///
/// Column layout:
///   - Col 0 (`num-width`): Sequential line numbers, NO internal horizontal dividers.
///   - Col 1 (`strip-width`): Auto-spanned rotated `-90deg` section label.
///   - Col 2 (`1fr`): Row body (standard row, flush `split`, or `matrix-row`).
#let _render-unified-table(
  items,
  data,
  theme,
  has-top-border: false,
  has-left-border: false,
) = {
  let cells = ()
  let y-cursor = 0

  // Track sets of row indices to drive the single-owner `stroke: (x, y) => ...` closure.
  let section-starts = ()
  let grid-rule-ys = ()
  let no-row-rule-ys = ()
  let no-strip-ys = ()
  let span-all-ys = ()

  let emit-num-cell(num-val) = {
    table.cell(
      inset: 0pt,
      align: center + horizon,
      box(
        width: 100%,
        height: theme.row-height,
        align(
          center + horizon,
          if num-val != none {
            text(size: theme.num-size, fill: theme.label-fill, safe-text(num-val))
          } else {
            []
          },
        ),
      ),
    )
  }

  for item in items {
    let kind = item.at("kind", default: "")

    if kind == "section" {
      section-starts.push(y-cursor)
      let sec-rows = item._rows
      let sec-tracks = item._tracks
      let has-strip = not is-empty(item.label)
      let s-fill = if item.strip-fill != auto { item.strip-fill } else { theme.strip-fill }

      if not has-strip {
        for dy in range(sec-tracks) {
          no-strip-ys.push(y-cursor + dy)
        }
      }

      let emitted-strip = false
      for r in sec-rows {
        let span = r.at("rowspan", default: 1)
        let nums = r._nums

        // First track of this row: Col 0 (number), optional Col 1 (auto-rowspan strip), Col 2 (body).
        cells.push(emit-num-cell(nums.at(0, default: none)))

        if has-strip and not emitted-strip {
          cells.push(
            table.cell(
              rowspan: sec-tracks,
              inset: 0pt,
              fill: s-fill,
              align: center + horizon,
              _render-vertical-label(item.label, sec-tracks, theme),
            ),
          )
          emitted-strip = true
        }

        let body = _render-row-body(r, data, item.label-width, (), theme)
        if has-strip {
          cells.push(table.cell(rowspan: span, inset: 0pt, body))
        } else {
          cells.push(table.cell(colspan: 2, rowspan: span, inset: 0pt, body))
        }

        // Additional tracks for `rowspan > 1` rows only need their sequential Col 0 line numbers.
        for dy in range(1, span) {
          cells.push(emit-num-cell(nums.at(dy, default: none)))
        }
        y-cursor += span
      }
    } else if kind == "matrix-section" {
      // Optional top full-width rows (e.g., Line 1: Fluid | Crit Press) span Col 1..2.
      if item._top-rows.len() > 0 {
        section-starts.push(y-cursor)
        for r in item._top-rows {
          let span = r.at("rowspan", default: 1)
          let nums = r._nums
          for dy in range(span) {
            no-strip-ys.push(y-cursor + dy)
            grid-rule-ys.push(y-cursor + dy)
          }
          cells.push(emit-num-cell(nums.at(0, default: none)))
          cells.push(
            table.cell(
              colspan: 2,
              rowspan: span,
              inset: 0pt,
              _render-row-body(r, data, auto, item.columns, theme),
            ),
          )
          for dy in range(1, span) {
            cells.push(emit-num-cell(nums.at(dy, default: none)))
          }
          y-cursor += span
        }
      }

      // Main matrix body with rotated vertical section label on the left.
      section-starts.push(y-cursor)
      let body-tracks = item._body-tracks
      let has-strip = not is-empty(item.label)
      let s-fill = if item.strip-fill != auto { item.strip-fill } else { theme.strip-fill }
      let emitted-strip = false

      for dy in range(body-tracks) {
        grid-rule-ys.push(y-cursor + dy)
        if not has-strip {
          no-strip-ys.push(y-cursor + dy)
        }
      }

      // Unnumbered column header row (e.g., Parameter | Units | Max | Norm | Min | Shut-Off)
      if item.headers.len() > 0 {
        cells.push(emit-num-cell(none))
        if has-strip and not emitted-strip {
          cells.push(
            table.cell(
              rowspan: body-tracks,
              inset: 0pt,
              fill: s-fill,
              align: center + horizon,
              _render-vertical-label(item.label, body-tracks, theme),
            ),
          )
          emitted-strip = true
        }
        let hdr-row = matrix-row(
          item.headers.at(0, default: ""),
          unit: item.headers.at(1, default: ""),
          values: if item.headers.len() > 2 { item.headers.slice(2) } else { () },
          header: true,
        )
        let hdr-body = _render-matrix-row(hdr-row, item.columns, data, theme)
        if has-strip {
          cells.push(table.cell(inset: 0pt, hdr-body))
        } else {
          cells.push(table.cell(colspan: 2, inset: 0pt, hdr-body))
        }
        y-cursor += 1
      }

      // Numbered matrix data rows
      for r in item._body-rows {
        let span = r.at("rowspan", default: 1)
        let nums = r._nums
        cells.push(emit-num-cell(nums.at(0, default: none)))
        if has-strip and not emitted-strip {
          cells.push(
            table.cell(
              rowspan: body-tracks,
              inset: 0pt,
              fill: s-fill,
              align: center + horizon,
              _render-vertical-label(item.label, body-tracks, theme),
            ),
          )
          emitted-strip = true
        }
        let body = _render-row-body(r, data, auto, item.columns, theme)
        if has-strip {
          cells.push(table.cell(rowspan: span, inset: 0pt, body))
        } else {
          cells.push(table.cell(colspan: 2, rowspan: span, inset: 0pt, body))
        }
        for dy in range(1, span) {
          cells.push(emit-num-cell(nums.at(dy, default: none)))
        }
        y-cursor += span
      }
    } else if kind == "revision-block" {
      section-starts.push(y-cursor)
      let span = item.rows
      for dy in range(span) {
        span-all-ys.push(y-cursor + dy)
        no-row-rule-ys.push(y-cursor + dy)
      }
      cells.push(
        table.cell(
          colspan: 3,
          rowspan: span,
          inset: 0pt,
          _render-revision-block(item, data, theme),
        ),
      )
      y-cursor += span
    } else if kind == "filler" {
      section-starts.push(y-cursor)
      let span = item.rows
      for dy in range(span) {
        span-all-ys.push(y-cursor + dy)
        no-row-rule-ys.push(y-cursor + dy)
      }
      cells.push(
        table.cell(
          colspan: 3,
          rowspan: span,
          inset: 0pt,
          box(width: 100%, height: span * theme.row-height),
        ),
      )
      y-cursor += span
    }
  }

  let total-tracks = y-cursor
  if total-tracks == 0 {
    return []
  }

  let is-grid = theme.style == "grid"

  table(
    columns: (theme.num-width, theme.strip-width, 1fr),
    rows: range(total-tracks).map(_ => theme.row-height),
    inset: 0pt,
    // Single-owner stroke closure:
    // - Outer edges (bottom, right, and top/left when owned by outer frame) are `none`.
    // - Col 0 (line-number strip) suppresses internal horizontal dividers.
    // - Section boundaries draw a full-width `section-stroke` across all 3 columns.
    stroke: (x, y) => (
      top: if y == 0 {
        if has-top-border { theme.section-stroke } else { none }
      } else if y in section-starts {
        theme.section-stroke
      } else if x == 0 or x == 1 {
        none
      } else if y in no-row-rule-ys {
        none
      } else if is-grid or (y in grid-rule-ys) {
        theme.row-stroke
      } else {
        none
      },
      bottom: none,
      left: if x == 0 {
        if has-left-border { theme.section-stroke } else { none }
      } else if x == 1 {
        if y in span-all-ys { none } else { theme.inner-stroke }
      } else {
        if (y in span-all-ys) or (y in no-strip-ys) { none } else { theme.inner-stroke }
      },
      right: none,
    ),
    ..cells,
  )
}

/// Render the unnumbered datasheet `header-block(...)` inside the top of the frame.
#let _render-header-block(hdr, data, theme) = {
  let rh = if hdr.row-height != auto { hdr.row-height } else { theme.header-row-height }
  let cols = hdr.columns
  let n-rows = if hdr.rows != auto {
    hdr.rows
  } else {
    let m = 1
    for c in cols {
      m = calc.max(m, c.len())
    }
    m
  }
  let total-h = n-rows * rh
  let has-left = hdr.left != none
  let is-grid = theme.style == "grid"

  let col-widths = ()
  if has-left {
    col-widths.push(hdr.left-width)
  }
  for _ in cols {
    col-widths.push(1fr)
  }

  let panels = ()
  if has-left {
    panels.push(
      box(
        width: 100%,
        height: total-h,
        fill: hdr.fill,
        inset: 1.5mm,
        align(center + horizon, hdr.left),
      ),
    )
  }

  for col-fields in cols {
    let field-rows = range(n-rows).map(i => {
      let f = if i < col-fields.len() { col-fields.at(i) } else { none }
      if f == none {
        return box(width: 100%, height: rh)
      }
      let res = resolve-value-unit(
        data,
        value: f.at("value", default: none),
        key: f.at("key", default: none),
        unit: f.at("unit", default: none),
        unit-key: f.at("unit-key", default: none),
      )
      let formatted = format-value(
        res.value,
        unit: res.unit,
        italic: theme.value-italic,
        fill: theme.value-fill,
        unit-fill: theme.label-fill,
        bool-labels: theme.bool-labels,
      )
      let is-boxed = f.at("boxed", default: false)
      let f-lw = f.at("label-width", default: hdr.label-width)

      let val-cell = if is-boxed {
        box(
          width: 100%,
          height: rh,
          inset: (x: 1.0mm, y: 0.35mm),
          box(
            width: 100%,
            height: 100%,
            stroke: 0.55pt + black,
            inset: (x: 1.0mm),
            fit-cell(
              text(weight: "bold", formatted),
              min-size: theme.min-shrink-size,
              align-x: left,
              align-y: horizon,
              height: 100%,
              enabled: _use-shrink(f.at("shrink", default: auto), theme),
            ),
          ),
        )
      } else {
        _render-value-box(
          formatted,
          height: rh,
          align-x: left,
          shrink-on: _use-shrink(f.at("shrink", default: auto), theme),
          theme: theme,
          underline-override: not is-grid,
        )
      }

      grid(
        columns: (f-lw, 1fr),
        rows: (rh,),
        stroke: (x, y) => (
          left: if x > 0 and is-grid and not is-boxed { theme.row-stroke } else { none },
          right: none,
          top: none,
          bottom: none,
        ),
        box(
          width: 100%,
          height: rh,
          inset: (x: theme.cell-pad-x),
          fit-cell(
            text(size: theme.header-size, weight: "bold", fill: theme.label-fill, safe-text(f.at("label", default: ""))),
            min-size: theme.min-shrink-size,
            align-x: left,
            align-y: horizon,
            height: rh,
            enabled: true,
          ),
        ),
        val-cell,
      )
    })

    panels.push(
      grid(
        columns: (1fr,),
        rows: range(n-rows).map(_ => rh),
        stroke: (x, y) => (
          top: if y > 0 and is-grid { theme.row-stroke } else { none },
          bottom: none,
          left: none,
          right: none,
        ),
        ..field-rows,
      ),
    )
  }

  grid(
    columns: col-widths,
    rows: (total-h,),
    stroke: (x, y) => (
      left: if x > 0 { theme.inner-stroke } else { none },
      right: none,
      top: none,
      bottom: none,
    ),
    ..panels,
  )
}

// ============================================================================
// 5. Public Top-Level Document Setup, Datasheet & Continuation Sheet API
// ============================================================================

/// Configure document-level page geometry, base typography, and Typst 0.12+
/// contextual running header/footer once at the top of a document.
/// Use `#show: datasheet-setup.with(...)` when generating multi-tag batches
/// or multi-page continuation sheets in a loop.
#let datasheet-setup(
  paper: auto,
  margin: auto,
  font: auto,
  style: "grid",
  running-header: none,
  running-footer: auto,
  footer-left: none,
  theme: (:),
  body,
) = {
  let t = resolve-theme(style: style, theme: theme)
  let eff-paper = if paper != auto { paper } else { t.paper }
  let eff-margin = if margin != auto { margin } else { t.margin }
  let eff-font = if font != auto { font } else { t.font }

  let eff-footer = if running-footer != auto {
    running-footer
  } else {
    // Strictly Typst 0.12+: counter(page).display() and .final() inside `context`.
    context {
      set text(size: t.footnote-size, fill: luma(60))
      grid(
        columns: (1fr, auto),
        align: (left + horizon, right + horizon),
        if footer-left != none { safe-text(footer-left) } else { [] },
        [Page #counter(page).display() of #counter(page).final().first()],
      )
    }
  }

  set page(
    paper: eff-paper,
    margin: eff-margin,
    header: running-header,
    footer: eff-footer,
    footer-descent: 35%,
  )
  set text(
    font: eff-font,
    size: t.font-size,
    fill: t.label-fill,
  )
  set par(leading: 0.45em)

  body
}

/// Format an optional per-tag sheet badge (`sheet: (1, 2)` -> `"Sheet 1 of 2"`).
#let _format-sheet-badge(sheet) = {
  if sheet == none {
    none
  } else if type(sheet) == array and sheet.len() >= 2 {
    [Sheet #safe-text(sheet.at(0)) of #safe-text(sheet.at(1))]
  } else {
    safe-text(sheet)
  }
}

/// Render a complete framed engineering datasheet from declarative bands.
///
/// - `standalone: true` (default) wraps the sheet in `datasheet-setup(...)` so
///   single-sheet files need only one `#datasheet(...)` call.
/// - `standalone: false` renders a repeatable sheet block suitable for
///   `#for tag in tags { datasheet(standalone: false, page-break: true, ...) }`.
/// - `sheet`: Optional per-tag indicator, e.g. `(1, 2)` -> `"Sheet 1 of 2"`.
#let datasheet(
  title: none,
  subtitle: none,
  data: (:),
  header: none,
  bands: (),
  footnote: none,
  footer-left: none,
  running-header: none,
  running-footer: auto,
  paper: auto,
  margin: auto,
  start-line: 1,
  sheet: none,
  style: "grid",
  theme: (:),
  standalone: true,
  page-break: false,
) = {
  let t = resolve-theme(style: style, theme: theme)
  let sheet-badge = _format-sheet-badge(sheet)

  let render-sheet = {
    if page-break {
      pagebreak(weak: true)
    }

    // Apply local text styling even when `standalone: false` so per-sheet
    // theme overrides (e.g., digital-review color ink) work cleanly in batches.
    set text(font: t.font, size: t.font-size, fill: t.label-fill)

    // Title bar above the outer frame.
    if not is-empty(title) or not is-empty(subtitle) or sheet-badge != none {
      let title-block = align(center)[
        #if not is-empty(title) {
          text(size: t.title-size, weight: "bold", tracking: 0.4pt, safe-text(title))
        }
        #if not is-empty(subtitle) {
          linebreak()
          text(size: t.subtitle-size, weight: "semibold", fill: luma(65), safe-text(subtitle))
        }
      ]
      block(
        width: 100%,
        below: 1.5mm,
        grid(
          columns: (1fr, auto, 1fr),
          align: (left + bottom, center + bottom, right + bottom),
          [],
          title-block,
          if sheet-badge != none {
            text(size: t.label-size, weight: "semibold", sheet-badge)
          } else {
            []
          },
        ),
      )
    }

    // Walk bands in sequential reading order, threading line numbers cleanly.
    let cur-line = start-line
    let rendered-parts = ()
    let has-above = false

    if header != none {
      rendered-parts.push(_render-header-block(header, data, t))
      has-above = true
    }

    for band in bands {
      if band == none {
        continue
      }
      let kind = band.at("kind", default: "")

      if kind == "rails" {
        let left-prep = _prepare-items(band.left, data, cur-line)
        cur-line = left-prep.next-line
        let right-prep = _prepare-items(band.right, data, cur-line)
        cur-line = right-prep.next-line

        let left-items = left-prep.items
        let right-items = right-prep.items

        if band.balance and left-prep.tracks != right-prep.tracks {
          if left-prep.tracks < right-prep.tracks {
            left-items = _pad-rail(left-items, right-prep.tracks - left-prep.tracks, band.balance-mode)
          } else {
            right-items = _pad-rail(right-items, left-prep.tracks - right-prep.tracks, band.balance-mode)
          }
        }

        // Dual-column locked rails: Left rail suppresses right edge; Right rail
        // owns the single center vertical divider (`has-left-border: true`).
        rendered-parts.push(
          grid(
            columns: band.ratio,
            column-gutter: 0pt,
            row-gutter: 0pt,
            _render-unified-table(
              left-items,
              data,
              t,
              has-top-border: has-above,
              has-left-border: false,
            ),
            _render-unified-table(
              right-items,
              data,
              t,
              has-top-border: has-above,
              has-left-border: true,
            ),
          ),
        )
        has-above = true
      } else {
        let prep = _prepare-items((band,), data, cur-line)
        cur-line = prep.next-line
        rendered-parts.push(
          _render-unified-table(
            prep.items,
            data,
            t,
            has-top-border: has-above,
            has-left-border: false,
          ),
        )
        has-above = true
      }
    }

    // Optional footnote strip locked cleanly inside the bottom of the outer frame.
    if not is-empty(footnote) {
      rendered-parts.push(
        block(
          width: 100%,
          stroke: (top: if has-above { t.section-stroke } else { none }),
          inset: (x: 1.8mm, y: 1.0mm),
          text(size: t.footnote-size, fill: t.label-fill, safe-text(footnote)),
        ),
      )
    }

    // Single outer frame border wrapping all stacked bands with zero vertical gap.
    block(
      width: 100%,
      stroke: t.outer-stroke,
      breakable: false,
      stack(dir: ttb, spacing: 0pt, ..rendered-parts),
    )
  }

  if standalone {
    datasheet-setup(
      paper: paper,
      margin: margin,
      style: style,
      running-header: running-header,
      running-footer: running-footer,
      footer-left: footer-left,
      theme: theme,
      render-sheet,
    )
  } else {
    render-sheet
  }
}

/// Convenience wrapper for Page 2+ continuation sheets (notes, sizing
/// calculations, extended revisions) inside a `#show: datasheet-setup(...)`
/// document or multi-tag batch loop.
#let continuation-sheet(
  title: none,
  subtitle: "CONTINUATION SHEET",
  data: (:),
  header: none,
  bands: (),
  footnote: none,
  start-line: 1,
  sheet: none,
  style: "grid",
  theme: (:),
  page-break: true,
) = {
  datasheet(
    title: title,
    subtitle: subtitle,
    data: data,
    header: header,
    bands: bands,
    footnote: footnote,
    start-line: start-line,
    sheet: sheet,
    style: style,
    theme: theme,
    standalone: false,
    page-break: page-break,
  )
}
