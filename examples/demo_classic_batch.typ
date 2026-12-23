// eng-grid: examples/demo_classic_batch.typ
// Secondary showcase demonstrating:
// 1. `style: "classic-isa"` underline-blank aesthetic
// 2. Multi-tag batch generation with `#show: datasheet-setup.with(...)`
// 3. Page 2 `continuation-sheet(...)` with per-tag `Sheet X of Y` badges
//    alongside global `Page X of Y` running footer
// 4. Optional digital-review color theme override (`value-fill`)
// 5. Blank template rendering (`data: (:)`) + auto-balanced unequal rails

#import "../src/lib.typ": *

#show: datasheet-setup.with(
  paper: "a4",
  style: "classic-isa",
  footer-left: "eng-grid — Classic Underline Preset & Batch Example",
)

#let populated = json("demo_data.json")

// Batch of 2 tags: Tag 1 populated (with Page 2 continuation), Tag 2 blank template.
#let batch = (
  (
    data: populated,
    has-continuation: true,
    review-theme: (value-fill: rgb("#0b3954")), // Optional digital-review ink override
  ),
  (
    data: (:), // Empty dict renders a clean printable blank datasheet template!
    has-continuation: false,
    review-theme: (:),
  ),
)

#let make-header() = header-block(
  left: align(center + horizon)[
    #text(size: 8pt, weight: "bold")[INSTRUMENTATION]
    #linebreak()
    #text(size: 6.2pt, fill: luma(80))[CLASSIC UNDERLINE PRESET]
  ],
  left-width: 24%,
  label-width: 16mm,
  columns: (
    (
      (label: "Project", key: "meta.project"),
      (label: "Unit", key: "meta.unit"),
      (label: "P.O. No.", key: "meta.po"),
      (label: "Item", key: "meta.item"),
    ),
    (
      (label: "Doc. No.", key: "meta.doc_no"),
      (label: "Tag No.", key: "meta.tag", boxed: true),
      (label: "Service", key: "meta.service"),
      (label: "Rev.", key: "meta.rev"),
    ),
  ),
)

#for (idx, item) in batch.enumerate() {
  let total-sheets = if item.has-continuation { 2 } else { 1 }

  datasheet(
    title: "CONTROL VALVE DATA SHEET",
    data: item.data,
    style: "classic-isa",
    theme: item.review-theme,
    standalone: false,
    page-break: idx > 0,
    sheet: (1, total-sheets),
    header: make-header(),
    bands: (
      section("GENERAL", (
        split(
          cell("Fluid", key: "process.fluid", width: 62%, label-width: 14mm),
          cell("Crit. Press Pc", key: "process.crit_press", width: 38%, label-width: 22mm),
        ),
        row("Pipe Line Size & Sch.", subrows: (
          subrow("In", key: "line.in_size"),
          subrow("Out", key: "line.out_size"),
        )),
        row("Pipe Line Insulation", key: "line.insulation"),
      )),

      // Deliberately unequal rail counts (Left: 10 tracks vs Right: 6 tracks + 2-row rev block)
      // to demonstrate automatic rail balancing expanding the revision block flush!
      rails(
        balance: true,
        balance-mode: "revision",
        left: (
          section("BODY / BONNET", (
            row("Type", prefix: "*", key: "body.type"),
            split(
              cell("Size", prefix: "*", key: "body.size", width: 30%),
              cell("ANSI Class", key: "body.ansi_class", width: 40%),
              cell("Rating", key: "body.rating", width: 30%),
            ),
            row("Body / Bonnet Matl", prefix: "*", key: "body.material"),
            row("End Connection", subrows: (
              subrow("In", key: "body.end_in"),
              subrow("Out", key: "body.end_out"),
            )),
            row("Packing Material", prefix: "*", key: "body.packing_matl"),
          )),
          section("TRIM", (
            row("Type", prefix: "*", key: "trim.type"),
            split(
              cell("Rated Cv", prefix: "*", key: "trim.rated_cv", width: 52%),
              cell("FL", key: "trim.fl", width: 48%),
            ),
            row("Plug / Disk Matl", prefix: "*", key: "trim.plug_matl"),
            row("Seat Material", prefix: "*", key: "trim.seat_matl"),
          )),
        ),
        right: (
          section("ACTUATOR", (
            row("Type", prefix: "*", key: "actuator.type"),
            row("Available Air", subrows: (
              subrow("Max", key: "actuator.air_max"),
              subrow("Min", key: "actuator.air_min"),
            )),
            split(
              cell("Fail Action", key: "actuator.fail_action", width: 56%),
              cell("Set At", key: "actuator.fail_set", width: 44%),
            ),
          )),
          section("TESTS", (
            row("Hydrostatic Test", key: "tests.hydro"),
            row("Seat Leakage", key: "tests.leakage"),
          )),
          // Starts at 2 rows; auto-balanced to 4 rows to align flush with Left Rail's 10 tracks!
          revision-block(rows: 2, key: "revisions"),
        ),
      ),
    ),
    footnote: "* Supplied by manufacturer unless otherwise specified.",
  )

  if item.has-continuation {
    continuation-sheet(
      title: "CONTROL VALVE DATA SHEET",
      subtitle: "CONTINUATION SHEET — SUPPLEMENTAL NOTES & SIZING",
      data: item.data,
      style: "classic-isa",
      theme: item.review-theme,
      start-line: 87,
      sheet: (2, total-sheets),
      header: make-header(),
      bands: (
        section("NOTES", (
          note-rows(10, title: "PROJECT NOTES:", key: "notes"),
        )),
        revision-block(rows: 4, key: "revisions"),
      ),
      footnote: "Continuation sheet shares parent tag metadata and advances line numbering from Line 87.",
    )
  }
}
