// eng-grid: examples/demo.typ
// Complete, single-page A4 engineering datasheet demonstrating:
// - Full-width metadata header block + top operating-case matrix (Lines 1–14)
// - Locked dual-column rails (Left: Lines 15–52; Right: Lines 53–86 + Revision Block)
// - Automatic `rowspan` calculation & `-90deg` rotated vertical section labels
// - Flush horizontal `split(...)` dividers & paired `rowspan: 2` `subrows`
// - JSON data binding, dynamic `unit-key` / `{value, unit}` resolution, safe `*`/`#`
// - Automatic `measure()` overflow shrinking preserving fixed 4.2mm row height
// - Strict Typst 0.12+ `context` page numbering

#import "../src/lib.typ": *

#let data = json("demo_data.json")

#datasheet(
  title: "CONTROL VALVE DATA SHEET",
  data: data,
  style: "grid", // Default crisp EPC full-cell grid; try "classic-isa" for underline form style
  theme: (
    row-height: 4.15mm,
  ),
  header: header-block(
    left: align(center + horizon)[
      #text(size: 8.5pt, weight: "bold", tracking: 0.5pt)[ENGINEERING]
      #linebreak()
      #text(size: 6.5pt, fill: luma(80))[GENERIC SPECIFICATION]
    ],
    left-width: 23%,
    label-width: 17mm,
    columns: (
      (
        (label: "Project", key: "meta.project"),
        (label: "Unit", key: "meta.unit"),
        (label: "P.O. No.", key: "meta.po"),
        (label: "Item No.", key: "meta.item"),
        (label: "Contract", key: "meta.contract"),
        (label: "Serial No.", key: "meta.serial"),
      ),
      (
        (label: "Doc. No.", key: "meta.doc_no"),
        (label: "Spec. No.", key: "meta.spec"),
        (label: "Tag No.", key: "meta.tag", boxed: true),
        (label: "P&ID Dwg", key: "meta.dwg"),
        (label: "Service", key: "meta.service"),
        (label: "Rev.", key: "meta.rev"),
      ),
    ),
  ),
  bands: (
    // ------------------------------------------------------------------------
    // FULL-WIDTH TOP BAND: Lines 1–14
    // ------------------------------------------------------------------------
    matrix-section(
      "SERVICE CONDITIONS",
      columns: (28%, 10%, 1fr, 1fr, 1fr, 1fr, 1fr),
      top-rows: (
        split(
          cell("Fluid", key: "process.fluid", width: 62%, label-width: 14mm),
          cell("Crit. Press Pc", key: "process.crit_press", width: 38%, label-width: 22mm),
        ),
      ),
      headers: ("", "Units", "Max Flow", "Normal", "Min Flow", "Shut-Off", "Design"),
      rows: (
        matrix-row("Flow Rate", unit-key: "units.flow", values: data.process.flow),
        matrix-row("Inlet Pressure", unit-key: "units.pressure", values: data.process.p_in),
        matrix-row("Outlet Pressure", unit-key: "units.pressure", values: data.process.p_out),
        matrix-row("Inlet Temperature", unit-key: "units.temperature", values: data.process.temp),
        matrix-row("Density / Sp. Grav.", unit: "kg/m³", values: data.process.density),
        matrix-row("Viscosity / Cp/Cv", unit: "cP", values: data.process.viscosity),
        matrix-row("Vapor Pressure", unit: "bara", values: data.process.vapor_p),
        matrix-row("Required Cv", prefix: "*", unit: "Cv", values: data.process.req_cv),
        matrix-row("Valve Travel", prefix: "*", unit: "%", values: data.process.travel),
        matrix-row("Allow. / Pred. SPL", unit: "dB(A)", values: data.process.spl),
        matrix-row("Flow Condition", unit: "—", values: data.process.regime),
        matrix-row("Allowable Delta-P", unit: "bar", values: data.process.allow_dp),
        matrix-row("Piping Geom. Factor", prefix: "*", unit: "Fp", values: data.process.fp),
      ),
    ),

    // ------------------------------------------------------------------------
    // LOCKED DUAL-COLUMN RAILS: Left 15–52 (38 tracks) | Right 53–86 + Rev (38 tracks)
    // ------------------------------------------------------------------------
    rails(
      left: (
        section("LINE", (
          row(
            "Pipe Line Size\n& Schedule",
            subrows: (
              subrow("In", key: "line.in_size"),
              subrow("Out", key: "line.out_size"),
            ),
          ),
          row("Pipe Line Insulation", key: "line.insulation"),
        )),

        section("VALVE BODY / BONNET", (
          row("Type", prefix: "*", key: "body.type"),
          split(
            cell("Size", prefix: "*", key: "body.size", width: 29%),
            cell("ANSI Class", key: "body.ansi_class", width: 41%),
            cell("Rating", key: "body.rating", width: 30%),
          ),
          row("Max Press / Temp", key: "body.max_pt"),
          row("Mfr & Model", prefix: "*", key: "body.mfr_model"),
          // Long material spec exercises automatic measure()-based font shrinking:
          row("Body / Bonnet Matl", prefix: "*", key: "body.material"),
          row("Liner Matl / ID", key: "body.liner"),
          row(
            "End\nConnection",
            subrows: (
              subrow("In", key: "body.end_in"),
              subrow("Out", key: "body.end_out"),
            ),
          ),
          row("Flange Face Finish", key: "body.flange_finish"),
          row("End Ext. / Matl", key: "body.end_ext"),
          row("Flow Direction", prefix: "*", key: "body.flow_dir"),
          row("Type of Bonnet", prefix: "*", key: "body.bonnet_type"),
          split(
            cell("Lub & Iso Valve", key: "body.lub_iso", width: 60%),
            cell("Lube", key: "body.lube", width: 40%),
          ),
          row("Packing Material", prefix: "*", key: "body.packing_matl"),
          row("Packing Type", prefix: "*", key: "body.packing_type"),
          row("Fugitive Emissions", key: "body.emissions"),
        )),

        section("TRIM", (
          row("Type", prefix: "*", key: "trim.type"),
          split(
            cell("Size", prefix: "*", key: "trim.size", width: 44%),
            cell("Rated Travel", key: "trim.travel", width: 56%),
          ),
          row("Characteristic", prefix: "*", key: "trim.characteristic"),
          row("Balanced / Unbal.", prefix: "*", key: "trim.balance"),
          split(
            cell("Rated Cv", prefix: "*", key: "trim.rated_cv", width: 54%),
            cell("FL", key: "trim.fl", width: 46%),
          ),
          // Contains literal `*` and `#` characters + long string auto-shrunk safely:
          row("Plug / Disk Matl", prefix: "*", key: "trim.plug_matl"),
          row("Seat Material", prefix: "*", key: "trim.seat_matl"),
          row("Cage / Guide Matl", prefix: "*", key: "trim.cage_matl"),
          row("Stem Material", prefix: "*", key: "trim.stem_matl"),
          row("Special Trim", key: "trim.special_trim"),
        )),

        section("SPECIALS / NOTES", (
          split(
            cell("Area Class", key: "specials.area_class", width: 38%),
            cell("Group", key: "specials.group", width: 31%),
            cell("Div / Zone", key: "specials.zone", width: 31%),
          ),
          // Long hazardous rating exercises automatic measure() shrink:
          row("Hazardous Cert.", key: "specials.haz_cert"),
          note-rows(7, title: "NOTES:", key: "notes"),
        )),
      ),

      right: (
        section("ACTUATOR", (
          row("Type", prefix: "*", key: "actuator.type"),
          row("Mfr & Model", prefix: "*", key: "actuator.mfr_model"),
          split(
            cell("Size", prefix: "*", key: "actuator.size", width: 46%),
            cell("Eff. Area", key: "actuator.eff_area", width: 54%),
          ),
          split(
            cell("On / Off", key: "actuator.on_off", width: 46%),
            cell("Modulating", key: "actuator.modulating", width: 54%),
          ),
          row("Spring Action", key: "actuator.spring_action"),
          row("Max Allow. Press", prefix: "*", key: "actuator.max_press"),
          row("Min Req. Press", prefix: "*", key: "actuator.min_press"),
          row(
            "Available Air\nSupply Press",
            subrows: (
              subrow("Max", key: "actuator.air_max"),
              subrow("Min", key: "actuator.air_min"),
            ),
          ),
          row("Bench Range", prefix: "*", key: "actuator.bench_range"),
          row("Act. Orientation", key: "actuator.orientation"),
          row("Handwheel Type", key: "actuator.handwheel"),
          split(
            cell("Air Fails Valve", key: "actuator.fail_action", width: 56%),
            cell("Set At", key: "actuator.fail_set", width: 44%),
          ),
          row("Stroking Time", key: "actuator.stroke_time"),
        )),

        section("POSITIONER", (
          row("Input Signal", key: "positioner.signal"),
          row("Type", prefix: "*", key: "positioner.type"),
          row("Mfr & Model", prefix: "*", key: "positioner.mfr_model"),
          row("On Incr. Signal", key: "positioner.action"),
          split(
            cell("Gauges", key: "positioner.gauges", width: 58%),
            cell("Bypass", key: "positioner.bypass", width: 42%),
          ),
          row("Cam Characteristic", key: "positioner.cam"),
          row("Protocol / Diag.", key: "positioner.protocol"),
        )),

        section("SWITCHES", (
          split(
            cell("Type", key: "switches.type", width: 62%),
            cell("Qty", key: "switches.qty", width: 38%),
          ),
          row("Mfr & Model", key: "switches.mfr_model"),
          row("Contacts / Rating", key: "switches.rating"),
          row("Actuation Points", key: "switches.points"),
          row("Enclosure", key: "switches.enclosure"),
        )),

        section("AIRSET", (
          row("Mfr & Model", key: "airset.mfr_model"),
          row("Set Pressure", key: "airset.set_press"),
          split(
            cell("Filter", key: "airset.filter", width: 54%),
            cell("Gauges", key: "airset.gauges", width: 46%),
          ),
          row("Tubing / Fittings", key: "airset.tubing"),
        )),

        section("TESTS", (
          row("Hydrostatic Test", key: "tests.hydro"),
          row("Seat Leakage Class", key: "tests.leakage"),
          row("NDE / PMI", key: "tests.nde"),
          row("Material Certs", key: "tests.certs"),
        )),

        // 4 tracks (1 header + 3 revision rows) -> 34 + 4 = 38 tracks locked flush with Left Rail!
        revision-block(rows: 4, key: "revisions"),
      ),
    ),
  ),
  footnote: "* Information supplied by manufacturer unless otherwise specified.",
  footer-left: "eng-grid v0.1.0 — Synthetic Engineering Datasheet Example",
)
