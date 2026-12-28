///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 16)
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 38 {
      sb.write_string("&amp;")
    } else if c == 60 {
      sb.write_string("&lt;")
    } else if c == 62 {
      sb.write_string("&gt;")
    } else if c == 34 {
      sb.write_string("&quot;")
    } else if c == 39 {
      sb.write_string("&#39;")
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
/// Format a finite floating-point number with `decimals` fractional digits (`0..4`).
fn fmt_fixed(x : Double, decimals : Int32) -> String {
  if x.is_nan() || x.is_inf() {
    return "0.0"
  }
  let d = if decimals < 0 { 0 } else if decimals > 4 { 4 } else { decimals }
  let scale = match d {
    0 => 1.0
    1 => 10.0
    2 => 100.0
    3 => 1000.0
    _ => 10000.0
  }
  let neg = x < 0.0
  let scaled = (x.abs() * scale + 0.5).floor().to_int64()
  let iscale = scale.to_int64()
  let int_part = scaled / iscale
  let frac_part = scaled % iscale
  let sb = StringBuilder(capacity=20)
  if neg && scaled > 0L {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  if d > 0 {
    sb.write_char('.')
    let fs = frac_part.to_string()
    let pad = d - fs.length()
    for _ in 0..<pad {
      sb.write_char('0')
    }
    sb.write_string(fs)
  }
  sb.to_string()
}

///|
let month_short_names : FixedArray[String] = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]

///|
/// Render a self-contained offline SVG climate dashboard combining monthly Dry-Bulb
/// min/mean/max range bars + ASHRAE 55 80% adaptive comfort band (top) with monthly
/// GHI / DNI / DHI solar irradiation bars in `kWh/m²` (bottom).
pub fn render_climate_svg(
  doc : EpwDocument,
  summary : ClimateSummary,
  comfort : ThermalComfortReport,
  cert : EpwAuditCertificate,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 {
    title
  } else {
    doc.station_label() + " — Annual Climate & Solar Profile"
  }
  let badge_bg = if cert.certified { "#166534" } else { "#991b1b" }
  let badge_txt = if cert.certified {
    "AUDIT CERTIFIED"
  } else {
    "AUDIT FAILED"
  }

  // Determine temperature axis bounds across monthly min/max and comfort bands
  let mut t_min = 0.0
  let mut t_max = 35.0
  for m in 0..<summary.monthly.length() {
    let row = summary.monthly[m]
    if row.record_count > 0 {
      if row.min_db_c < t_min {
        t_min = row.min_db_c
      }
      if row.max_db_c > t_max {
        t_max = row.max_db_c
      }
    }
  }
  let y_t_min = (t_min / 10.0).floor() * 10.0 - 5.0
  let y_t_max = (t_max / 10.0).ceil() * 10.0 + 5.0
  let t_span = if y_t_max - y_t_min > 1.0 { y_t_max - y_t_min } else { 40.0 }

  // Determine solar irradiation axis upper bound
  let mut s_max = 100.0
  for m in 0..<summary.monthly.length() {
    let row = summary.monthly[m]
    if row.ghi_kwh_m2 > s_max {
      s_max = row.ghi_kwh_m2
    }
    if row.dni_kwh_m2 > s_max {
      s_max = row.dni_kwh_m2
    }
  }
  let y_s_max = (s_max / 50.0).ceil() * 50.0

  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 960 660\" width=\"960\" height=\"660\" font-family=\"system-ui,-apple-system,Segoe UI,Roboto,sans-serif\">\n",
  )
  sb.write_string("<rect width=\"960\" height=\"660\" fill=\"#f8fafc\"/>\n")

  // Header bar
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"960\" height=\"70\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"24\" y=\"30\" fill=\"#f8fafc\" font-size=\"18\" font-weight=\"700\">",
  )
  sb.write_string(xml_escape(heading))
  sb.write_string("</text>\n")
  sb.write_string("<text x=\"24\" y=\"52\" fill=\"#94a3b8\" font-size=\"12\">")
  sb.write_string(
    "Lat " +
    fmt_fixed(doc.location.latitude_deg, 2) +
    " deg | Lon " +
    fmt_fixed(doc.location.longitude_deg, 2) +
    " deg | TZ " +
    fmt_fixed(doc.location.time_zone_hr, 1) +
    " | Elev " +
    fmt_fixed(doc.location.elevation_m, 0) +
    " m | Mean " +
    fmt_fixed(summary.annual_mean_db_c, 1) +
    " C | GHI " +
    fmt_fixed(summary.annual_ghi_kwh_m2, 0) +
    " kWh/m2/yr",
  )
  sb.write_string("</text>\n")

  // Audit badge
  sb.write_string(
    "<rect x=\"792\" y=\"18\" width=\"144\" height=\"32\" rx=\"6\" fill=\"" +
    badge_bg +
    "\"/>\n",
  )
  sb.write_string(
    "<text x=\"864\" y=\"39\" text-anchor=\"middle\" fill=\"#ffffff\" font-size=\"12\" font-weight=\"700\">" +
    badge_txt +
    "</text>\n",
  )

  // Panel 1: Monthly Temperature + ASHRAE 55 Adaptive 80% Comfort Band
  let px0 = 76.0
  let pw = 840.0
  let p1_top = 104.0
  let p1_h = 216.0
  let p1_bot = p1_top + p1_h
  sb.write_string(
    "<rect x=\"76\" y=\"104\" width=\"840\" height=\"216\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "<text x=\"76\" y=\"94\" fill=\"#0f172a\" font-size=\"13\" font-weight=\"700\">Monthly Dry-Bulb Temperature (Min / Mean / Max, C) &amp; ASHRAE 55 80% Adaptive Comfort Band</text>\n",
  )

  // Horizontal grid lines for temperature panel (5 ticks)
  for k in 0..<=4 {
    let frac = k.to_double() / 4.0
    let tv = y_t_min + frac * t_span
    let yy = p1_bot - frac * p1_h
    sb.write_string(
      "<line x1=\"76\" y1=\"" +
      fmt_fixed(yy, 1) +
      "\" x2=\"916\" y2=\"" +
      fmt_fixed(yy, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n",
    )
    sb.write_string(
      "<text x=\"68\" y=\"" +
      fmt_fixed(yy + 4.0, 1) +
      "\" text-anchor=\"end\" fill=\"#475569\" font-size=\"11\">" +
      fmt_fixed(tv, 0) +
      "C</text>\n",
    )
  }

  let col_w = pw / 12.0
  // ASHRAE 55 adaptive 80% comfort shaded zone per applicable month
  for m in 0..<12 {
    if m < comfort.monthly.length() && comfort.monthly[m].applicable {
      let cm = comfort.monthly[m]
      let cx = px0 + m.to_double() * col_w
      let y_hi = p1_bot - (cm.high_80_c - y_t_min) / t_span * p1_h
      let y_lo = p1_bot - (cm.low_80_c - y_t_min) / t_span * p1_h
      let bh = if y_lo - y_hi > 1.0 { y_lo - y_hi } else { 1.0 }
      sb.write_string(
        "<rect x=\"" +
        fmt_fixed(cx + 4.0, 1) +
        "\" y=\"" +
        fmt_fixed(y_hi, 1) +
        "\" width=\"" +
        fmt_fixed(col_w - 8.0, 1) +
        "\" height=\"" +
        fmt_fixed(bh, 1) +
        "\" fill=\"#bbf7d0\" fill-opacity=\"0.65\"/>\n",
      )
    }
  }

  // Monthly min-max range bars + mean polyline
  let poly_pts = StringBuilder(capacity=256)
  for m in 0..<12 {
    let row = summary.monthly[m]
    let cx = px0 + (m.to_double() + 0.5) * col_w
    let y_max = p1_bot - (row.max_db_c - y_t_min) / t_span * p1_h
    let y_min = p1_bot - (row.min_db_c - y_t_min) / t_span * p1_h
    let y_mean = p1_bot - (row.mean_db_c - y_t_min) / t_span * p1_h
    let rh = if y_min - y_max > 2.0 { y_min - y_max } else { 2.0 }
    sb.write_string(
      "<rect x=\"" +
      fmt_fixed(cx - 10.0, 1) +
      "\" y=\"" +
      fmt_fixed(y_max, 1) +
      "\" width=\"20\" height=\"" +
      fmt_fixed(rh, 1) +
      "\" rx=\"3\" fill=\"#38bdf8\" fill-opacity=\"0.55\" stroke=\"#0284c7\" stroke-width=\"1\"/>\n",
    )
    if m > 0 {
      poly_pts.write_char(' ')
    }
    poly_pts.write_string(fmt_fixed(cx, 1))
    poly_pts.write_char(',')
    poly_pts.write_string(fmt_fixed(y_mean, 1))
  }
  sb.write_string(
    "<polyline fill=\"none\" stroke=\"#dc2626\" stroke-width=\"2.5\" points=\"" +
    poly_pts.to_string() +
    "\"/>\n",
  )
  for m in 0..<12 {
    let row = summary.monthly[m]
    let cx = px0 + (m.to_double() + 0.5) * col_w
    let y_mean = p1_bot - (row.mean_db_c - y_t_min) / t_span * p1_h
    sb.write_string(
      "<circle cx=\"" +
      fmt_fixed(cx, 1) +
      "\" cy=\"" +
      fmt_fixed(y_mean, 1) +
      "\" r=\"3.5\" fill=\"#dc2626\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(cx, 1) +
      "\" y=\"337\" text-anchor=\"middle\" fill=\"#334155\" font-size=\"11\" font-weight=\"600\">" +
      month_short_names[m] +
      "</text>\n",
    )
  }

  // Panel 1 legend
  sb.write_string(
    "<rect x=\"620\" y=\"83\" width=\"12\" height=\"10\" fill=\"#bbf7d0\" stroke=\"#16a34a\"/>" +
    "<text x=\"636\" y=\"92\" fill=\"#334155\" font-size=\"11\">ASHRAE 55 80%</text>" +
    "<rect x=\"742\" y=\"83\" width=\"12\" height=\"10\" fill=\"#38bdf8\" fill-opacity=\"0.6\" stroke=\"#0284c7\"/>" +
    "<text x=\"758\" y=\"92\" fill=\"#334155\" font-size=\"11\">Min-Max</text>" +
    "<line x1=\"826\" y1=\"88\" x2=\"844\" y2=\"88\" stroke=\"#dc2626\" stroke-width=\"2.5\"/>" +
    "<text x=\"849\" y=\"92\" fill=\"#334155\" font-size=\"11\">Mean</text>\n",
  )

  // Panel 2: Monthly Solar Irradiation (GHI, DNI, DHI in kWh/m^2)
  let p2_top = 382.0
  let p2_h = 212.0
  let p2_bot = p2_top + p2_h
  sb.write_string(
    "<rect x=\"76\" y=\"382\" width=\"840\" height=\"212\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  sb.write_string(
    "<text x=\"76\" y=\"372\" fill=\"#0f172a\" font-size=\"13\" font-weight=\"700\">Monthly Solar Irradiation (GHI / DNI / DHI, kWh/m2)</text>\n",
  )

  for k in 0..<=4 {
    let frac = k.to_double() / 4.0
    let sv = frac * y_s_max
    let yy = p2_bot - frac * p2_h
    sb.write_string(
      "<line x1=\"76\" y1=\"" +
      fmt_fixed(yy, 1) +
      "\" x2=\"916\" y2=\"" +
      fmt_fixed(yy, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n",
    )
    sb.write_string(
      "<text x=\"68\" y=\"" +
      fmt_fixed(yy + 4.0, 1) +
      "\" text-anchor=\"end\" fill=\"#475569\" font-size=\"11\">" +
      fmt_fixed(sv, 0) +
      "</text>\n",
    )
  }

  for m in 0..<12 {
    let row = summary.monthly[m]
    let gx = px0 + m.to_double() * col_w + 10.0
    let bw = 15.0
    let h_ghi = row.ghi_kwh_m2 / y_s_max * p2_h
    let h_dni = row.dni_kwh_m2 / y_s_max * p2_h
    let h_dhi = row.dhi_kwh_m2 / y_s_max * p2_h

    sb.write_string(
      "<rect x=\"" +
      fmt_fixed(gx, 1) +
      "\" y=\"" +
      fmt_fixed(p2_bot - h_ghi, 1) +
      "\" width=\"" +
      fmt_fixed(bw, 1) +
      "\" height=\"" +
      fmt_fixed(h_ghi, 1) +
      "\" fill=\"#f59e0b\"/>\n",
    )
    sb.write_string(
      "<rect x=\"" +
      fmt_fixed(gx + 17.0, 1) +
      "\" y=\"" +
      fmt_fixed(p2_bot - h_dni, 1) +
      "\" width=\"" +
      fmt_fixed(bw, 1) +
      "\" height=\"" +
      fmt_fixed(h_dni, 1) +
      "\" fill=\"#ea580c\"/>\n",
    )
    sb.write_string(
      "<rect x=\"" +
      fmt_fixed(gx + 34.0, 1) +
      "\" y=\"" +
      fmt_fixed(p2_bot - h_dhi, 1) +
      "\" width=\"" +
      fmt_fixed(bw, 1) +
      "\" height=\"" +
      fmt_fixed(h_dhi, 1) +
      "\" fill=\"#6366f1\"/>\n",
    )
    let cx = px0 + (m.to_double() + 0.5) * col_w
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(cx, 1) +
      "\" y=\"611\" text-anchor=\"middle\" fill=\"#334155\" font-size=\"11\" font-weight=\"600\">" +
      month_short_names[m] +
      "</text>\n",
    )
  }

  // Panel 2 legend
  sb.write_string(
    "<rect x=\"702\" y=\"361\" width=\"12\" height=\"10\" fill=\"#f59e0b\"/>" +
    "<text x=\"718\" y=\"370\" fill=\"#334155\" font-size=\"11\">GHI</text>" +
    "<rect x=\"762\" y=\"361\" width=\"12\" height=\"10\" fill=\"#ea580c\"/>" +
    "<text x=\"778\" y=\"370\" fill=\"#334155\" font-size=\"11\">DNI</text>" +
    "<rect x=\"822\" y=\"361\" width=\"12\" height=\"10\" fill=\"#6366f1\"/>" +
    "<text x=\"838\" y=\"370\" fill=\"#334155\" font-size=\"11\">DHI</text>\n",
  )

  // Footer provenance line
  sb.write_string("<text x=\"24\" y=\"644\" fill=\"#64748b\" font-size=\"11\">")
  sb.write_string(
    "moonbit-epw | Solar Closure RMSE: " +
    fmt_fixed(cert.solar_closure_rmse_wh_m2, 3) +
    " Wh/m2 | Adaptive 80% Comfort: " +
    fmt_fixed(comfort.adaptive_80_pct, 1) +
    "% | Peak Sun: " +
    fmt_fixed(summary.daily_peak_sun_hours, 2) +
    " h/day | SHA-256: " +
    cert.canonical_sha256_hex,
  )
  sb.write_string("</text>\n</svg>\n")
  sb.to_string()
}

///|
fn write_wedge_path(
  sb : StringBuilder,
  cx : Double,
  cy : Double,
  r_in : Double,
  r_out : Double,
  ang_start_deg : Double,
  ang_end_deg : Double,
  fill_hex : String,
) -> Unit {
  if r_out <= r_in + 0.2 {
    return
  }
  // Meteorological compass: 0 deg = North (up = -Y), clockwise positive
  let a0 = (ang_start_deg - 90.0) * DEG_TO_RAD
  let a1 = (ang_end_deg - 90.0) * DEG_TO_RAD
  let x1 = cx + r_in * @math.cos(a0)
  let y1 = cy + r_in * @math.sin(a0)
  let x2 = cx + r_out * @math.cos(a0)
  let y2 = cy + r_out * @math.sin(a0)
  let x3 = cx + r_out * @math.cos(a1)
  let y3 = cy + r_out * @math.sin(a1)
  let x4 = cx + r_in * @math.cos(a1)
  let y4 = cy + r_in * @math.sin(a1)
  sb.write_string("<path d=\"M ")
  sb.write_string(fmt_fixed(x1, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(y1, 2))
  sb.write_string(" L ")
  sb.write_string(fmt_fixed(x2, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(y2, 2))
  sb.write_string(" A ")
  sb.write_string(fmt_fixed(r_out, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(r_out, 2))
  sb.write_string(" 0 0 1 ")
  sb.write_string(fmt_fixed(x3, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(y3, 2))
  sb.write_string(" L ")
  sb.write_string(fmt_fixed(x4, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(y4, 2))
  sb.write_string(" A ")
  sb.write_string(fmt_fixed(r_in, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(r_in, 2))
  sb.write_string(" 0 0 0 ")
  sb.write_string(fmt_fixed(x1, 2))
  sb.write_char(' ')
  sb.write_string(fmt_fixed(y1, 2))
  sb.write_string(
    " Z\" fill=\"" + fill_hex + "\" stroke=\"#ffffff\" stroke-width=\"0.6\"/>\n",
  )
}

///|
/// Render a self-contained offline 16-sector Polar Wind Rose SVG chart with stacked speed classes.
pub fn render_wind_rose_svg(
  doc : EpwDocument,
  wind_rose : WindRoseReport,
  cert : EpwAuditCertificate,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 {
    title
  } else {
    doc.station_label() + " — 16-Sector Polar Wind Rose"
  }
  let badge_bg = if cert.certified { "#166534" } else { "#991b1b" }
  let badge_txt = if cert.certified {
    "AUDIT CERTIFIED"
  } else {
    "AUDIT FAILED"
  }

  let mut max_freq = 5.0
  for s in 0..<wind_rose.sectors.length() {
    if wind_rose.sectors[s].frequency_pct > max_freq {
      max_freq = wind_rose.sectors[s].frequency_pct
    }
  }
  let ring_max = (max_freq / 5.0).ceil() * 5.0
  let cx = 310.0
  let cy = 355.0
  let r_inner = 34.0
  let r_outer = 225.0
  let r_span = r_outer - r_inner

  let sb = StringBuilder(capacity=8192)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 760 640\" width=\"760\" height=\"640\" font-family=\"system-ui,-apple-system,Segoe UI,Roboto,sans-serif\">\n",
  )
  sb.write_string("<rect width=\"760\" height=\"640\" fill=\"#f8fafc\"/>\n")
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"760\" height=\"68\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"24\" y=\"30\" fill=\"#f8fafc\" font-size=\"17\" font-weight=\"700\">" +
    xml_escape(heading) +
    "</text>\n",
  )
  sb.write_string(
    "<text x=\"24\" y=\"51\" fill=\"#94a3b8\" font-size=\"12\">Prevailing: " +
    xml_escape(wind_rose.prevailing_sector) +
    " | Mean: " +
    fmt_fixed(wind_rose.overall_mean_speed_ms, 2) +
    " m/s | Max: " +
    fmt_fixed(wind_rose.overall_max_speed_ms, 1) +
    " m/s | Calm (&lt;" +
    fmt_fixed(wind_rose.calm_threshold_ms, 1) +
    " m/s): " +
    fmt_fixed(wind_rose.calm_pct, 1) +
    "%</text>\n",
  )
  sb.write_string(
    "<rect x=\"596\" y=\"18\" width=\"140\" height=\"32\" rx=\"6\" fill=\"" +
    badge_bg +
    "\"/>\n",
  )
  sb.write_string(
    "<text x=\"666\" y=\"39\" text-anchor=\"middle\" fill=\"#ffffff\" font-size=\"12\" font-weight=\"700\">" +
    badge_txt +
    "</text>\n",
  )

  // Concentric percentage rings
  for k in 1..<=4 {
    let frac = k.to_double() / 4.0
    let rr = r_inner + frac * r_span
    let pct = frac * ring_max
    sb.write_string(
      "<circle cx=\"" +
      fmt_fixed(cx, 1) +
      "\" cy=\"" +
      fmt_fixed(cy, 1) +
      "\" r=\"" +
      fmt_fixed(rr, 1) +
      "\" fill=\"none\" stroke=\"#cbd5e1\" stroke-width=\"1\" stroke-dasharray=\"3,3\"/>\n",
    )
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(cx + 4.0, 1) +
      "\" y=\"" +
      fmt_fixed(cy - rr + 12.0, 1) +
      "\" fill=\"#64748b\" font-size=\"10\">" +
      fmt_fixed(pct, 0) +
      "%</text>\n",
    )
  }

  // 16 compass radial spokes & labels
  for s in 0..<16 {
    let ang_deg = s.to_double() * 22.5
    let rad = (ang_deg - 90.0) * DEG_TO_RAD
    let x_out = cx + r_outer * @math.cos(rad)
    let y_out = cy + r_outer * @math.sin(rad)
    sb.write_string(
      "<line x1=\"" +
      fmt_fixed(cx, 1) +
      "\" y1=\"" +
      fmt_fixed(cy, 1) +
      "\" x2=\"" +
      fmt_fixed(x_out, 1) +
      "\" y2=\"" +
      fmt_fixed(y_out, 1) +
      "\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n",
    )
    let lx = cx + (r_outer + 20.0) * @math.cos(rad)
    let ly = cy + (r_outer + 20.0) * @math.sin(rad) + 4.0
    let weight = if s % 4 == 0 { "700" } else { "500" }
    let fsize = if s % 4 == 0 { "12" } else { "10" }
    sb.write_string(
      "<text x=\"" +
      fmt_fixed(lx, 1) +
      "\" y=\"" +
      fmt_fixed(ly, 1) +
      "\" text-anchor=\"middle\" fill=\"#0f172a\" font-size=\"" +
      fsize +
      "\" font-weight=\"" +
      weight +
      "\">" +
      compass_labels[s] +
      "</text>\n",
    )
  }

  // Stacked speed wedges per 22.5-deg sector (18-deg wedge width for crisp spacing)
  let valid_d = if wind_rose.valid_hours > 0 {
    wind_rose.valid_hours.to_double()
  } else {
    1.0
  }
  for s in 0..<wind_rose.sectors.length() {
    let sec = wind_rose.sectors[s]
    let a0 = sec.center_deg - 9.0
    let a1 = sec.center_deg + 9.0
    let p1 = 100.0 * sec.bin_light_count.to_double() / valid_d
    let p2 = 100.0 * sec.bin_moderate_count.to_double() / valid_d
    let p3 = 100.0 * sec.bin_fresh_count.to_double() / valid_d
    let p4 = 100.0 * sec.bin_strong_count.to_double() / valid_d

    let r0 = r_inner
    let r1 = r0 + p1 / ring_max * r_span
    let r2 = r1 + p2 / ring_max * r_span
    let r3 = r2 + p3 / ring_max * r_span
    let r4 = r3 + p4 / ring_max * r_span

    write_wedge_path(sb, cx, cy, r0, r1, a0, a1, "#38bdf8")
    write_wedge_path(sb, cx, cy, r1, r2, a0, a1, "#22c55e")
    write_wedge_path(sb, cx, cy, r2, r3, a0, a1, "#f59e0b")
    write_wedge_path(sb, cx, cy, r3, r4, a0, a1, "#ef4444")
  }

  // Center calm circle
  sb.write_string(
    "<circle cx=\"" +
    fmt_fixed(cx, 1) +
    "\" cy=\"" +
    fmt_fixed(cy, 1) +
    "\" r=\"" +
    fmt_fixed(r_inner, 1) +
    "\" fill=\"#ffffff\" stroke=\"#64748b\" stroke-width=\"1.5\"/>\n",
  )
  sb.write_string(
    "<text x=\"" +
    fmt_fixed(cx, 1) +
    "\" y=\"" +
    fmt_fixed(cy - 3.0, 1) +
    "\" text-anchor=\"middle\" fill=\"#334155\" font-size=\"10\" font-weight=\"700\">CALM</text>\n",
  )
  sb.write_string(
    "<text x=\"" +
    fmt_fixed(cx, 1) +
    "\" y=\"" +
    fmt_fixed(cy + 12.0, 1) +
    "\" text-anchor=\"middle\" fill=\"#0f172a\" font-size=\"11\" font-weight=\"700\">" +
    fmt_fixed(wind_rose.calm_pct, 1) +
    "%</text>\n",
  )

  // Right-side legend card
  sb.write_string(
    "<rect x=\"576\" y=\"132\" width=\"164\" height=\"196\" rx=\"8\" fill=\"#ffffff\" stroke=\"#cbd5e1\"/>\n",
  )
  sb.write_string(
    "<text x=\"592\" y=\"158\" fill=\"#0f172a\" font-size=\"13\" font-weight=\"700\">Wind Speed (m/s)</text>\n",
  )
  let legend_items : Array[(String, String)] = [
    ("#38bdf8", "0.5 - 3.0 (Light)"),
    ("#22c55e", "3.0 - 6.0 (Moderate)"),
    ("#f59e0b", "6.0 - 10.0 (Fresh)"),
    ("#ef4444", ">= 10.0 (Strong)"),
  ]
  for i in 0..<legend_items.length() {
    let (color, label) = legend_items[i]
    let ly = 180 + i * 28
    sb.write_string(
      "<rect x=\"592\" y=\"" +
      ly.to_string() +
      "\" width=\"14\" height=\"14\" rx=\"2\" fill=\"" +
      color +
      "\"/>\n",
    )
    sb.write_string(
      "<text x=\"614\" y=\"" +
      (ly + 11).to_string() +
      "\" fill=\"#334155\" font-size=\"11\">" +
      xml_escape(label) +
      "</text>\n",
    )
  }
  sb.write_string(
    "<text x=\"592\" y=\"308\" fill=\"#475569\" font-size=\"11\">Valid Hours: " +
    wind_rose.valid_hours.to_string() +
    "</text>\n",
  )

  sb.write_string(
    "<text x=\"24\" y=\"624\" fill=\"#64748b\" font-size=\"11\">moonbit-epw | 16-Sector Meteorological Wind Rose | SHA-256: " +
    cert.canonical_sha256_hex +
    "</text>\n</svg>\n",
  )
  sb.to_string()
}

///|
/// Render a complete self-contained offline HTML5 Building-Energy & HVAC Climate Report
/// embedding both inline SVGs (Climate/Solar Chart + 16-Sector Wind Rose), ASHRAE design conditions,
/// monthly HDD/CDD & solar tables, ASHRAE 55 comfort & bioclimatic zones, and the audit certificate.
pub fn render_climate_html(
  doc : EpwDocument,
  summary : ClimateSummary,
  hdd_cdd : DegreeDaysReport,
  design : DesignDaysReport,
  wind_rose : WindRoseReport,
  comfort : ThermalComfortReport,
  cert : EpwAuditCertificate,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 {
    title
  } else {
    doc.station_label() + " — EnergyPlus Weather (.epw) Climate Report"
  }
  let svg_climate = render_climate_svg(doc, summary, comfort, cert)
  let svg_wind = render_wind_rose_svg(doc, wind_rose, cert)

  let sb = StringBuilder(capacity=24576)
  sb.write_string("<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n")
  sb.write_string("<meta charset=\"utf-8\"/>\n")
  sb.write_string(
    "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"/>\n",
  )
  sb.write_string("<title>")
  sb.write_string(xml_escape(heading))
  sb.write_string("</title>\n<style>\n")
  sb.write_string(
    "body{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;margin:0;padding:24px;background:#f1f5f9;color:#0f172a;line-height:1.5}\n",
  )
  sb.write_string(
    ".wrap{max-width:1120px;margin:0 auto;background:#fff;border-radius:12px;box-shadow:0 2px 10px rgba(15,23,42,.08);overflow:hidden}\n",
  )
  sb.write_string(
    "header{background:#0f172a;color:#f8fafc;padding:22px 28px;display:flex;justify-content:space-between;align-items:center;gap:16px;flex-wrap:wrap}\n",
  )
  sb.write_string(
    "header h1{margin:0;font-size:20px} .sub{color:#94a3b8;font-size:13px;margin-top:4px}\n",
  )
  sb.write_string(
    ".badge{padding:6px 14px;border-radius:6px;font-weight:700;font-size:12px;color:#fff;background:" +
    (if cert.certified { "#166534" } else { "#991b1b" }) +
    "}\n",
  )
  sb.write_string("main{padding:24px 28px}\n")
  sb.write_string(
    ".kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(175px,1fr));gap:12px;margin-bottom:24px}\n",
  )
  sb.write_string(
    ".kpi{background:#f8fafc;border:1px solid #e2e8f0;border-radius:8px;padding:12px 14px}\n",
  )
  sb.write_string(
    ".kpi .lbl{font-size:11px;text-transform:uppercase;color:#64748b;font-weight:600}\n",
  )
  sb.write_string(
    ".kpi .val{font-size:20px;font-weight:700;color:#0f172a;margin-top:2px}\n",
  )
  sb.write_string(
    "h2{font-size:16px;margin:26px 0 10px;border-bottom:2px solid #e2e8f0;padding-bottom:6px}\n",
  )
  sb.write_string(
    ".chart{margin:12px 0 20px;overflow-x:auto;border:1px solid #e2e8f0;border-radius:8px;background:#f8fafc;padding:8px}\n",
  )
  sb.write_string(
    "table{width:100%;border-collapse:collapse;font-size:12.5px;margin-bottom:18px}\n",
  )
  sb.write_string(
    "th,td{border:1px solid #e2e8f0;padding:6px 8px;text-align:right} th:first-child,td:first-child{text-align:left}\n",
  )
  sb.write_string(
    "th{background:#f8fafc;color:#334155;font-weight:700} tr:nth-child(even){background:#fcfcfd}\n",
  )
  sb.write_string(
    "code{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:11.5px;background:#f1f5f9;padding:2px 5px;border-radius:4px}\n",
  )
  sb.write_string("</style>\n</head>\n<body>\n<div class=\"wrap\">\n<header>\n")
  sb.write_string("<div><h1>" + xml_escape(heading) + "</h1>")
  sb.write_string(
    "<div class=\"sub\">WMO " +
    xml_escape(doc.location.wmo_number) +
    " | Lat " +
    fmt_fixed(doc.location.latitude_deg, 2) +
    "&deg; | Lon " +
    fmt_fixed(doc.location.longitude_deg, 2) +
    "&deg; | TZ UTC" +
    fmt_fixed(doc.location.time_zone_hr, 1) +
    " | Elevation " +
    fmt_fixed(doc.location.elevation_m, 0) +
    " m | Records: " +
    doc.records.length().to_string() +
    "</div></div>\n",
  )
  sb.write_string(
    "<div class=\"badge\">" +
    (if cert.certified { "AUDIT CERTIFIED" } else { "AUDIT FAILED" }) +
    "</div>\n</header>\n<main>\n",
  )

  // KPI cards
  sb.write_string("<div class=\"kpis\">\n")
  let kpis : Array[(String, String)] = [
    ("Annual Mean Temp", fmt_fixed(summary.annual_mean_db_c, 2) + " &deg;C"),
    (
      "HDD (" + fmt_fixed(hdd_cdd.hdd_base, 1) + "&deg;C)",
      fmt_fixed(hdd_cdd.annual_hdd_hourly, 1) + " &deg;C&middot;d",
    ),
    (
      "CDD (" + fmt_fixed(hdd_cdd.cdd_base, 1) + "&deg;C)",
      fmt_fixed(hdd_cdd.annual_cdd_hourly, 1) + " &deg;C&middot;d",
    ),
    ("Annual GHI", fmt_fixed(summary.annual_ghi_kwh_m2, 1) + " kWh/m&sup2;"),
    ("Peak Sun Hours", fmt_fixed(summary.daily_peak_sun_hours, 2) + " h/day"),
    (
      "ASHRAE 0.4% Cooling",
      fmt_fixed(design.cooling_04_db_c, 1) +
      " / " +
      fmt_fixed(design.cooling_04_mcwb_c, 1) +
      " &deg;C",
    ),
    ("ASHRAE 99.6% Heating", fmt_fixed(design.heating_996_db_c, 1) + " &deg;C"),
    (
      "ASHRAE 55 Adaptive 80%",
      comfort.adaptive_80_hours.to_string() +
      " h (" +
      fmt_fixed(comfort.adaptive_80_pct, 1) +
      "%)",
    ),
  ]
  for i in 0..<kpis.length() {
    let (lbl, val) = kpis[i]
    sb.write_string(
      "<div class=\"kpi\"><div class=\"lbl\">" +
      lbl +
      "</div><div class=\"val\">" +
      val +
      "</div></div>\n",
    )
  }
  sb.write_string("</div>\n")

  // Embedded SVGs
  sb.write_string(
    "<h2>1. Annual Temperature, Comfort Band &amp; Solar Irradiation</h2>\n<div class=\"chart\">",
  )
  sb.write_string(svg_climate)
  sb.write_string("</div>\n")

  sb.write_string(
    "<h2>2. 16-Sector Polar Wind Rose</h2>\n<div class=\"chart\">",
  )
  sb.write_string(svg_wind)
  sb.write_string("</div>\n")

  // ASHRAE Design Conditions table
  sb.write_string(
    "<h2>3. ASHRAE Climatic Design Conditions &amp; Extremes</h2>\n<table><thead><tr><th>Metric</th><th>Value</th><th>Coincident / Detail</th></tr></thead><tbody>\n",
  )
  sb.write_string(
    "<tr><td>Cooling 0.4% Dry-Bulb</td><td>" +
    fmt_fixed(design.cooling_04_db_c, 2) +
    " &deg;C</td><td>MCWB " +
    fmt_fixed(design.cooling_04_mcwb_c, 2) +
    " &deg;C | Enthalpy " +
    fmt_fixed(design.cooling_04_enthalpy_kj_kg, 2) +
    " kJ/kg</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Cooling 1.0% Dry-Bulb</td><td>" +
    fmt_fixed(design.cooling_10_db_c, 2) +
    " &deg;C</td><td>MCWB " +
    fmt_fixed(design.cooling_10_mcwb_c, 2) +
    " &deg;C | Enthalpy " +
    fmt_fixed(design.cooling_10_enthalpy_kj_kg, 2) +
    " kJ/kg</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Cooling 2.0% Dry-Bulb</td><td>" +
    fmt_fixed(design.cooling_20_db_c, 2) +
    " &deg;C</td><td>MCWB " +
    fmt_fixed(design.cooling_20_mcwb_c, 2) +
    " &deg;C</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Heating 99.0% / 99.6% Dry-Bulb</td><td>" +
    fmt_fixed(design.heating_990_db_c, 2) +
    " / " +
    fmt_fixed(design.heating_996_db_c, 2) +
    " &deg;C</td><td>Extreme Min " +
    fmt_fixed(design.extreme_min_db_c, 2) +
    " &deg;C | Extreme Max " +
    fmt_fixed(design.extreme_max_db_c, 2) +
    " &deg;C</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Mean Diurnal Range</td><td>" +
    fmt_fixed(design.mean_diurnal_range_c, 2) +
    " &deg;C</td><td>Annual Max Dew-Point " +
    fmt_fixed(design.annual_max_dp_c, 2) +
    " &deg;C</td></tr>\n",
  )
  sb.write_string("</tbody></table>\n")

  // Monthly table
  sb.write_string(
    "<h2>4. Monthly Climate, Degree-Days &amp; Solar Irradiation</h2>\n<table><thead><tr><th>Month</th><th>Mean DB (&deg;C)</th><th>Min/Max (&deg;C)</th><th>RH (%)</th><th>HDD (hr)</th><th>CDD (hr)</th><th>GHI (kWh/m&sup2;)</th><th>DNI (kWh/m&sup2;)</th><th>DHI (kWh/m&sup2;)</th><th>Adaptive 80% (h)</th></tr></thead><tbody>\n",
  )
  for m in 0..<12 {
    let ms = summary.monthly[m]
    let md = hdd_cdd.monthly[m]
    let mc = comfort.monthly[m]
    sb.write_string(
      "<tr><td>" +
      month_short_names[m] +
      "</td><td>" +
      fmt_fixed(ms.mean_db_c, 2) +
      "</td><td>" +
      fmt_fixed(ms.min_db_c, 1) +
      " / " +
      fmt_fixed(ms.max_db_c, 1) +
      "</td><td>" +
      fmt_fixed(ms.mean_rh_pct, 1) +
      "</td><td>" +
      fmt_fixed(md.hdd_hourly, 1) +
      "</td><td>" +
      fmt_fixed(md.cdd_hourly, 1) +
      "</td><td>" +
      fmt_fixed(ms.ghi_kwh_m2, 1) +
      "</td><td>" +
      fmt_fixed(ms.dni_kwh_m2, 1) +
      "</td><td>" +
      fmt_fixed(ms.dhi_kwh_m2, 1) +
      "</td><td>" +
      mc.hours_in_80.to_string() +
      "</td></tr>\n",
    )
  }
  sb.write_string("</tbody></table>\n")

  // Bioclimatic 6-zone breakdown
  sb.write_string(
    "<h2>5. Building Bioclimatic Strategy Hours (6-Zone Exhaustive Partition)</h2>\n<table><thead><tr><th>Bioclimatic Zone</th><th>Hours</th><th>Share (%)</th></tr></thead><tbody>\n",
  )
  let valid_h = if comfort.valid_hours > 0 {
    comfort.valid_hours.to_double()
  } else {
    1.0
  }
  let zones : Array[(String, Int32)] = [
    (
      "Static Thermal Comfort (20-26 C, 20-70% RH)",
      comfort.comfort_static_hours,
    ),
    (
      "Natural Ventilation Potential (20-29 C, DP <= 18 C)",
      comfort.natural_ventilation_hours,
    ),
    (
      "Dehumidification Required (20-29 C, DP > 18 C)",
      comfort.dehumidification_hours,
    ),
    ("Active Cooling (> 29 C)", comfort.active_cooling_hours),
    (
      "Passive Solar Heating (10-20 C, GHI >= 150 Wh/m2)",
      comfort.passive_solar_heating_hours,
    ),
    ("Active Heating (< 20 C, low solar)", comfort.active_heating_hours),
  ]
  for i in 0..<zones.length() {
    let (zn, cnt) = zones[i]
    sb.write_string(
      "<tr><td>" +
      zn +
      "</td><td>" +
      cnt.to_string() +
      "</td><td>" +
      fmt_fixed(100.0 * cnt.to_double() / valid_h, 2) +
      "%</td></tr>\n",
    )
  }
  sb.write_string("</tbody></table>\n")

  // Physical QC Audit Certificate
  sb.write_string(
    "<h2>6. Independent Physical Quality-Control Audit Certificate</h2>\n<table><thead><tr><th>Audit Dimension</th><th>Measured Value</th><th>Status</th></tr></thead><tbody>\n",
  )
  sb.write_string(
    "<tr><td>Chronological Coverage</td><td>" +
    cert.record_count.to_string() +
    " / " +
    cert.expected_record_count.to_string() +
    " (breaks=" +
    cert.chronological_breaks.to_string() +
    ")</td><td>" +
    (if cert.chronological_ok && cert.full_year_coverage {
      "PASS"
    } else {
      "CHECK"
    }) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Daytime Solar Closure RMSE / Max &amp; Clearness Index k_t</td><td>" +
    fmt_fixed(cert.solar_closure_rmse_wh_m2, 3) +
    " / " +
    fmt_fixed(cert.solar_closure_max_err_wh_m2, 3) +
    " Wh/m&sup2; | max k_t=" +
    fmt_fixed(cert.max_clearness_index_kt, 3) +
    " (" +
    cert.daytime_solar_hours.to_string() +
    " hrs)</td><td>" +
    (if cert.nighttime_rad_violations == 0 &&
      cert.negative_radiation_violations == 0 &&
      cert.clearness_index_violations == 0 {
      "PASS"
    } else {
      "FAIL"
    }) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Psychrometric Consistency (T_dp &le; T_db &amp; Magnus RH RMSE)</td><td>DP&gt;DB: " +
    cert.dew_point_exceeds_dry_bulb_count.to_string() +
    " | RH RMSE: " +
    fmt_fixed(cert.rh_magnus_rmse_pct, 3) +
    "%</td><td>" +
    (if cert.dew_point_exceeds_dry_bulb_count == 0 &&
      cert.rh_magnus_violations == 0 {
      "PASS"
    } else {
      "FAIL"
    }) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Temperature Unit Invariance (&deg;C vs &deg;F HDD/CDD)</td><td>" +
    cert.temp_unit_invariance_err.to_string() +
    "</td><td>" +
    (if cert.temp_unit_invariance_err <= 1.0e-12 { "PASS" } else { "FAIL" }) +
    "</td></tr>\n",
  )
  sb.write_string(
    "<tr><td>Canonical SHA-256 Digest</td><td colspan=\"2\"><code>" +
    cert.canonical_sha256_hex +
    "</code></td></tr>\n",
  )
  sb.write_string("</tbody></table>\n</main>\n</div>\n</body>\n</html>\n")
  sb.to_string()
}
