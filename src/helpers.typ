// eng-grid: src/helpers.typ
// Value lookup, literal character safety, unit resolution, and Typst 0.12+
// measure()-based overflow protection for fixed-height datasheet cells.

/// Safely checks whether a resolved value should be treated as empty/blank.
#let is-empty(val) = {
  val == none or val == "" or val == []
}

/// Look up `key` inside a JSON/YAML dictionary `data`.
/// Supports both flat keys (`"body_material"`) and dot-separated nested paths
/// (`"valve.body.material"`). Returns `default` if not found or if `data` is
/// empty/non-dictionary (enabling zero-config blank template rendering).
#let lookup(data, key, default: none) = {
  if data == none or key == none or type(data) != dictionary {
    return default
  }
  // Exact flat key takes precedence (even if the key itself contains dots).
  if type(key) == str and key in data {
    return data.at(key)
  }
  if type(key) == str and "." in key {
    let cur = data
    for seg in key.split(".") {
      if type(cur) == dictionary and seg in cur {
        cur = cur.at(seg)
      } else {
        return default
      }
    }
    return cur
  }
  default
}

/// Convert strings, numbers, booleans, arrays, or `none` into safe literal
/// Typst content. Because strings inserted via `[#val]` are never parsed as
/// Typst markup, literal `*`, `#`, `_`, `$`, and `@` characters render safely
/// without triggering unclosed-delimiter or code-mode errors.
/// Pre-built `content` values are passed through unchanged.
#let safe-text(val, bool-labels: ("Yes", "No")) = {
  if val == none {
    return []
  }
  let t = type(val)
  if t == content {
    val
  } else if t == str {
    [#val]
  } else if t == int or t == float {
    [#str(val)]
  } else if t == bool {
    [#(if val { bool-labels.at(0) } else { bool-labels.at(1) })]
  } else if t == array {
    [#val.map(v => if type(v) == str { v } else { str(v) }).join(", ")]
  } else {
    [#repr(val)]
  }
}

/// Resolve a cell's value and optional unit from `data` (JSON/YAML) plus
/// explicit fallbacks.
///
/// Supported unit forms:
/// 1. Structured dictionary in data: `{ "value": 42.5, "unit": "barg" }`
/// 2. Dynamic `unit-key` lookup in `data` (e.g., `"units.pressure"`)
/// 3. Static `unit` string or content on the row/cell definition
///
/// Returns `(value: ..., unit: ..., bound: bool)`.
#let resolve-value-unit(
  data,
  value: none,
  key: none,
  unit: none,
  unit-key: none,
) = {
  let raw = if key != none { lookup(data, key, default: none) } else { none }
  let dyn-unit = if unit-key != none {
    lookup(data, unit-key, default: none)
  } else {
    none
  }

  // Case 1: Structured `{ value, unit }` object in bound data.
  if type(raw) == dictionary and "value" in raw {
    let v = raw.at("value", default: none)
    let u = raw.at("unit", default: none)
    let final-unit = if not is-empty(u) {
      u
    } else if not is-empty(dyn-unit) {
      dyn-unit
    } else {
      unit
    }
    return (
      value: if is-empty(v) { value } else { v },
      unit: final-unit,
      bound: not is-empty(v),
    )
  }

  // Case 2: Scalar/content value from data key or inline `value`.
  let final-val = if not is-empty(raw) { raw } else { value }
  let final-unit = if not is-empty(dyn-unit) { dyn-unit } else { unit }
  let is-bound = (not is-empty(raw)) or (key == none and not is-empty(value))
  (
    value: final-val,
    unit: final-unit,
    bound: is-bound,
  )
}

/// Format a resolved value and optional unit with distinct data styling
/// (italic monochrome black by default, overridable via theme) vs. upright
/// units. Returns empty content when value is absent so blank forms stay clean.
#let format-value(
  val,
  unit: none,
  italic: true,
  fill: black,
  unit-italic: false,
  unit-fill: black,
  show-unit-when-empty: false,
  bool-labels: ("Yes", "No"),
) = {
  if is-empty(val) {
    if show-unit-when-empty and not is-empty(unit) {
      return text(
        style: if unit-italic { "italic" } else { "normal" },
        fill: unit-fill,
        safe-text(unit, bool-labels: bool-labels),
      )
    }
    return []
  }

  let styled-val = text(
    style: if italic { "italic" } else { "normal" },
    fill: fill,
    safe-text(val, bool-labels: bool-labels),
  )

  if is-empty(unit) {
    styled-val
  } else {
    styled-val + [ ] + text(
      style: if unit-italic { "italic" } else { "normal" },
      fill: unit-fill,
      safe-text(unit, bool-labels: bool-labels),
    )
  }
}

/// Auto-shrink single-line cell content using Typst 0.12+ `layout()` +
/// `context` + `measure()` so long engineering values (e.g., material specs or
/// hazardous area certifications) fit within the available cell width without
/// inflating fixed row heights or breaking dual-rail bottom alignment.
///
/// - `enabled`: Set `false` to keep the base font size without shrinking.
/// - `min-size`: Lower bound for font scaling (default `4.5pt`).
/// - `step`: Refinement decrement per verification pass (default `0.25pt`).
/// - `safety`: Multiplicative margin on the initial proportional estimate to
///   account for non-linear kerning/hinting across font sizes.
/// - `height`: Fixed vertical container height (clips if still wider than
///   `size.width` at `min-size`, preserving strict row-height locking).
/// - `allow-wrap`: When `true` (e.g., multi-row labels), allows line wrapping
///   without single-line boxing.
#let fit-cell(
  body,
  min-size: 4.5pt,
  step: 0.25pt,
  safety: 0.96,
  align-x: left,
  align-y: horizon,
  height: auto,
  enabled: true,
  allow-wrap: false,
) = {
  if body == none or body == [] {
    return []
  }

  if allow-wrap or not enabled {
    return block(
      width: 100%,
      height: height,
      clip: true,
      align(align-x + align-y, if allow-wrap { body } else { box(body) }),
    )
  }

  layout(size => context {
    let avail = size.width
    // Defensively bypass shrinking if layout width is unconstrained or zero.
    if avail == auto or avail <= 0pt {
      return block(
        width: 100%,
        height: height,
        clip: true,
        align(align-x + align-y, box(body)),
      )
    }

    let base-size = text.size
    let natural = measure(box(body)).width
    let chosen = base-size

    if natural > avail and natural > 0pt {
      let est = base-size * (avail / natural) * safety
      chosen = calc.max(min-size, est)

      // Up to 3 fast measure() refinement passes to ensure crisp non-clipping fit.
      for _ in range(3) {
        let w = measure(box(text(size: chosen, body))).width
        if w <= avail or chosen <= min-size {
          break
        }
        chosen = calc.max(min-size, chosen - step)
      }
    }

    let final-w = measure(box(text(size: chosen, body))).width
    block(
      width: 100%,
      height: height,
      clip: true,
      align(
        align-x + align-y,
        box(width: final-w + 0.5pt, text(size: chosen, body)),
      ),
    )
  })
}
