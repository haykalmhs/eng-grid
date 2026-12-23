// eng-grid: src/lib.typ
// Public API entrypoint for the `eng-grid` Typst package.

#import "helpers.typ": (
  fit-cell,
  format-value,
  is-empty,
  lookup,
  resolve-value-unit,
  safe-text,
)

#import "engine.typ": (
  cell,
  continuation-sheet,
  datasheet,
  datasheet-setup,
  default-theme,
  header-block,
  matrix-row,
  matrix-section,
  note-rows,
  rails,
  resolve-theme,
  revision-block,
  row,
  section,
  split,
  subrow,
)
