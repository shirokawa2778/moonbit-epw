///|
test "all 5 healthy full-year fixtures pass independent physical QC audit" {
  let names : Array[String] = [
    "temperate_tmy", "hot_arid_tmy", "cold_subarctic_tmy", "temperate_future_2050",
    "temperate_leap_8784",
  ]
  for i in 0..<names.length() {
    let doc = @epw.generate_fixture_epw(names[i]).unwrap()
    let cert = @epw.audit_epw(doc)
    assert_true(cert.certified)
    assert_eq(cert.chronological_breaks, 0)
    assert_true(cert.full_year_coverage)
    assert_true(cert.daytime_solar_hours > 3000)
    assert_true(cert.solar_closure_rmse_wh_m2 < 0.05)
    assert_true(cert.rh_magnus_rmse_pct < 0.05)
    assert_eq(cert.nighttime_rad_violations, 0)
    assert_eq(cert.dew_point_exceeds_dry_bulb_count, 0)
    assert_eq(cert.wind_violations, 0)
    assert_eq(cert.pressure_sanity_violations, 0)
    assert_true(cert.temp_unit_invariance_err < 1.0e-12)
    assert_eq(cert.canonical_sha256_hex.length(), 64)
  }
}

///|
test "defective_audit fixture fails QC audit catching all 5 injected physical violations" {
  let cert = @epw.audit_epw(@epw.fixture_defective_audit())
  assert_eq(cert.certified, false)
  assert_true(cert.solar_closure_max_err_wh_m2 > 200.0)
  assert_true(cert.nighttime_rad_violations >= 1)
  assert_true(cert.dew_point_exceeds_dry_bulb_count >= 1)
  assert_true(cert.wind_violations >= 1)
  assert_true(cert.missing_dry_bulb_count >= 500)
  assert_true(cert.max_missing_rate_pct > 5.0)
  assert_true(cert.issues.length() >= 5)
}

///|
test "audit fails closed on chronological gap when an hourly record is dropped" {
  let base = @epw.fixture_temperate_tmy()
  let trimmed : Array[@epw.EpwRecord] = Array(capacity=8759)
  for i in 0..<base.records.length() {
    if i != 100 {
      trimmed.push(base.records[i])
    }
  }
  let broken : @epw.EpwDocument = { ..base, records: trimmed, }
  let cert = @epw.audit_epw(broken)
  assert_eq(cert.certified, false)
  assert_eq(cert.chronological_ok, false)
  assert_eq(cert.chronological_breaks, 1)
  assert_eq(cert.full_year_coverage, false)
}

///|
test "audit fails closed when all solar radiation fields are missing (no self-consistent illusion)" {
  let base = @epw.fixture_temperate_tmy()
  let no_rad : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    no_rad.push({
      ..base.records[i],
      ghi_wh_m2: 9999.0,
      dni_wh_m2: 9999.0,
      dhi_wh_m2: 9999.0,
    })
  }
  let doc : @epw.EpwDocument = { ..base, records: no_rad, }
  let cfg : @epw.AuditConfig = {
    ..@epw.AuditConfig::default(),
    max_missing_rate_pct: 100.0,
  }
  let cert = @epw.audit_epw(doc, config=cfg)
  assert_eq(cert.certified, false)
  assert_eq(cert.daytime_solar_hours, 0)
}

///|
test "audit fails closed on negative radiation and ISA barometric pressure altitude anomaly" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i == 12 {
      recs.push({ ..base.records[i], ghi_wh_m2: -15.0, })
    } else if i == 20 {
      recs.push({ ..base.records[i], atmos_pressure_pa: 40000.0, })
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_eq(cert.negative_radiation_violations, 1)
  assert_eq(cert.pressure_sanity_violations, 1)
}

///|
test "audit fails closed on LeapYearObserved header mismatch with Feb 29 records" {
  let leap = @epw.fixture_temperate_leap_8784()
  let mismatch : @epw.EpwDocument = {
    ..leap,
    holidays_dst: { ..leap.holidays_dst, leap_year_observed: false, },
  }
  let cert = @epw.audit_epw(mismatch)
  assert_eq(cert.certified, false)
  assert_true(cert.issues.length() >= 1)
}

///|
test "partial-year climate slice fails default require_full_year and passes with require_full_year=false" {
  let base = @epw.fixture_temperate_tmy()
  let jan_only : Array[@epw.EpwRecord] = Array(capacity=744)
  for i in 0..<744 {
    jan_only.push(base.records[i])
  }
  let sub : @epw.EpwDocument = { ..base, records: jan_only, }
  let strict_cert = @epw.audit_epw(sub)
  assert_eq(strict_cert.certified, false)

  let partial_cfg : @epw.AuditConfig = {
    ..@epw.AuditConfig::default(),
    require_full_year: false,
  }
  let relaxed_cert = @epw.audit_epw(sub, config=partial_cfg)
  assert_true(relaxed_cert.certified)
  assert_eq(relaxed_cert.chronological_breaks, 0)
}

///|
test "pure MoonBit offline climate SVG chart renders valid SVG with XML escaping and audit badge" {
  let doc = @epw.fixture_temperate_tmy()
  let summary = @epw.compute_solar_summary(doc)
  let comfort = @epw.compute_thermal_comfort(doc)
  let cert = @epw.audit_epw(doc)
  let svg = @epw.render_climate_svg(
    doc,
    summary,
    comfort,
    cert,
    title="Boulder <TMY> & \"Solar\" Profile",
  )
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.has_suffix("</svg>\n"))
  assert_true(svg.contains("AUDIT CERTIFIED"))
  assert_true(svg.contains("&lt;TMY&gt; &amp; &quot;Solar&quot;"))
  assert_true(svg.contains("ASHRAE 55 80%"))
  assert_true(svg.contains(cert.canonical_sha256_hex))
}

///|
test "pure MoonBit offline 16-sector Polar Wind Rose SVG renders compass and calm metrics" {
  let doc = @epw.fixture_hot_arid_tmy()
  let wr = @epw.compute_wind_rose(doc).unwrap()
  let cert = @epw.audit_epw(doc)
  let svg = @epw.render_wind_rose_svg(doc, wr, cert)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.has_suffix("</svg>\n"))
  assert_true(svg.contains("16-Sector Polar Wind Rose"))
  assert_true(svg.contains("CALM"))
  assert_true(svg.contains("Prevailing: " + wr.prevailing_sector))
  assert_true(svg.contains(cert.canonical_sha256_hex))
}

///|
test "pure MoonBit offline HTML5 climate report embeds both SVGs, ASHRAE tables, and SHA-256" {
  let doc = @epw.fixture_temperate_tmy()
  let summary = @epw.compute_solar_summary(doc)
  let dd = @epw.compute_hdd_cdd(doc)
  let design = @epw.compute_design_days(doc).unwrap()
  let wr = @epw.compute_wind_rose(doc).unwrap()
  let comfort = @epw.compute_thermal_comfort(doc)
  let cert = @epw.audit_epw(doc)
  let html = @epw.render_climate_html(
    doc, summary, dd, design, wr, comfort, cert,
  )
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.has_suffix("</html>\n"))
  assert_true(html.contains("<svg "))
  assert_true(html.contains("ASHRAE Climatic Design Conditions"))
  assert_true(html.contains("Building Bioclimatic Strategy Hours"))
  assert_true(
    html.contains("Independent Physical Quality-Control Audit Certificate"),
  )
  assert_true(html.contains(cert.canonical_sha256_hex))
}
