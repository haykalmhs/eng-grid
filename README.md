# `eng-grid`

An open-source, Typst 0.12+ **irregular-grid layout engine for dense engineering datasheets** (inspired by ISA-20-style instrumentation and equipment specification forms).

## Features

- **Declarative Section & Row API** — `section(...)` computes `rowspan` automatically from its rows and renders centered `-90deg` rotated vertical side labels (`reflow: true`) with automatic `measure()` shrink protection on short sections.
- **Flush Sub-Column Splits & Paired Sub-Rows** — `split(...)` renders arbitrary horizontal partitions (`Size | ANSI Class | Rating`, `Filter | Gauges`, `Area Class | Group | Div`) and `row(..., subrows: (...))` renders paired `In`/`Out` or `Max`/`Min` lines with flush internal dividers and **zero doubled outer borders**.
- **Automatic Sequential Line Numbering** — Thread line numbers cleanly across full-width bands (`1–14`), left rails (`15–52`), right rails (`53–86`), and Page 2+ continuation sheets (`87+`) with zero horizontal dividers inside the line-number strip.
- **Locked Dual-Column Rail Alignment** — Fixed configurable `row-height` (default `4.2mm`) inside unified native Typst `table`s plus automatic rail balancing (`balance: true`) so left and right rail bottom edges lock flush to the pixel.
- **Overflow Protection via `measure()`** — Automatic single-line font shrinking (`shrink: true` by default, opt-out per cell with `shrink: false`) down to `min-shrink-size` with hard height clipping so long engineering strings never break rail alignment.
- **Dual Visual Presets** — Crisp modern EPC full-cell borders (`style: "grid"`, default) and classic fill-in underline form styling (`style: "classic-isa"`). Pure monochrome black by default (upright labels, italic bound values) with optional theme color overrides.
- **JSON / YAML Data Binding & Blank Templates** — Flat and dot-path key lookup (`"body.material"`), static `unit`, dynamic `unit-key`, `{ "value": ..., "unit": ... }` objects, literal `*`/`#` safety, and zero-config blank printable templates when `data: (:)`.
- **Single-Sheet, Batch & Continuation Support** — Render one sheet via `datasheet(...)`, loop over an array of tags after `#show: datasheet-setup.with(...)`, and attach Page 2+ `continuation-sheet(...)` pages with optional `Sheet X of Y` indicators alongside `context [Page #counter(page).display() of #counter(page).final().first()]`.

---

## Installation

### Local Package (`@local`)

Copy (or symlink) this repository into your Typst local packages directory under `local/eng-grid/0.1.0`:

- **Linux:** `~/.local/share/typst/packages/local/eng-grid/0.1.0`
- **macOS:** `~/Library/Application Support/typst/packages/local/eng-grid/0.1.0`
- **Windows:** `%APPDATA%\typst\packages\local\eng-grid\0.1.0`

```bash
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/typst/packages/local/eng-grid"
ln -s "$(pwd)" "${XDG_DATA_HOME:-$HOME/.local/share}/typst/packages/local/eng-grid/0.1.0"
```

Then import it from any Typst document:

```typst
#import "@local/eng-grid:0.1.0": *
```

### Future Typst Universe (`@preview`)

Once published to Typst Universe:

```typst
#import "@preview/eng-grid:0.1.0": *
```

---

## Quick Start

```typst
#import "@local/eng-grid:0.1.0": *

// Works identically with json("data.json") or yaml("data.yaml"), or (:) for a blank form
#let data = json("demo_data.json")

#datasheet(
  title: "CONTROL VALVE DATA SHEET",
  data: data,
  style: "grid", // or "classic-isa"
  bands: (
    rails(
      left: (
        section("LINE", (
          row("Pipe Line Size & Sch.", subrows: (
            subrow("In", key: "line.in_size"),
            subrow("Out", key: "line.out_size"),
          )),
          row("Pipe Line Insulation", key: "line.insulation"),
        )),
        section("BODY", (
          split(
            cell("Size", prefix: "*", key: "body.size", width: 30%),
            cell("ANSI Class", key: "body.ansi_class", width: 40%),
            cell("Rating", key: "body.rating", width: 30%),
          ),
          row("Body Material", prefix: "*", key: "body.material"),
        )),
      ),
      right: (
        section("TESTS", (
          row("Hydrostatic Test", key: "tests.hydro"),
          row("Seat Leakage", key: "tests.leakage"),
        )),
        revision-block(rows: 3, key: "revisions"),
      ),
    ),
  ),
  footnote: "* Supplied by manufacturer unless otherwise specified.",
)
```

---

## Public API Reference

| Symbol | Purpose |
|---|---|
| `datasheet(...)` | Top-level framed datasheet wrapper (`title`, `subtitle`, `data`, `header`, `bands`, `footnote`, `start-line`, `sheet`, `style`, `theme`, `standalone`, `page-break`). |
| `datasheet-setup(...)` | Document-level `#show:` rule configuring paper, margins, font, and Typst 0.12+ contextual `Page X of Y` footer once for multi-tag batch PDFs. |
| `continuation-sheet(...)` | Page 2+ continuation wrapper (`standalone: false, page-break: true`) sharing tag header metadata and advancing `start-line`. |
| `header-block(...)` | Unnumbered metadata grid at the top of the frame with optional `left` panel and `boxed: true` field highlights. |
| `section(label, rows, ..)` | Groups rows with automatic `rowspan` calculation and `-90deg` rotated vertical side label (`label: none` spans full width). |
| `matrix-section(label, columns, headers, rows, top-rows)` | Full-width multi-column operating-case table (e.g., `SERVICE CONDITIONS`) with aligned sub-headers and optional full-width `top-rows`. |
| `rails(left, right, ratio, balance, balance-mode)` | Dual-column locked rail container with automatic bottom-edge balancing (`"revision"` or `"filler"`). |
| `row(label, value, key, unit, unit-key, rowspan, shrink, prefix, subrows, ..)` | Standard key-value row, blank template row, or paired multi-track `subrows` (`In`/`Out`, `Max`/`Min`). |
| `subrow(label, value, key, unit, unit-key, ..)` | Individual sub-row inside `row(..., subrows: (...))`. |
| `split(..cells, rowspan, numbered)` | Arbitrary horizontal sub-column split with flush internal vertical dividers and zero doubled outer borders. |
| `cell(label, value, key, unit, unit-key, width, align, shrink, prefix, ..)` | Sub-cell inside `split(...)`. |
| `matrix-row(label, unit, unit-key, values, keys, prefix, header, ..)` | Multi-column row inside `matrix-section(...)`. |
| `note-rows(count, title, key, lines, ..)` | Generates `count` sequential ruled note lines from an array or newline-separated string. |
| `revision-block(rows, columns, widths, key, data)` | Fixed-height revision history table occupying exact `rows * row-height` tracks. |
| `fit-cell(body, min-size, ..)` | Typst 0.12+ `layout()` + `context` + `measure()` auto-shrink helper. |
| `lookup(data, key, default)` | Flat and dot-path dictionary lookup (`"valve.body.material"`). |
| `safe-text(val)` | Renders strings, numbers, booleans, and arrays literally without Typst markup parsing of `*` or `#`. |

---

## Safe Handling of Literal `*` and `#`

Pass labels and values as **strings** (`"* Type"`, `"ANSI #300"`, `"316SS *Stellite #6*"`) or use `prefix: "*"` for manufacturer-supplied field markers — `eng-grid` renders strings via `safe-text(...)` so literal `*` and `#` never trigger unclosed bold delimiters or code-mode errors. If you pass Typst content blocks `[...]`, escape literal symbols as `\*` and `\#`.

## Compiling the Examples

```bash
typst compile examples/demo.typ examples/demo.pdf
typst compile examples/demo_classic_batch.typ examples/demo_classic_batch.pdf
```

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
