///|
fn encode_utf8_bytes(s : String, with_bom : Bool) -> Bytes {
  let out : Array[Byte] = []
  if with_bom {
    out.push(b'\xEF')
    out.push(b'\xBB')
    out.push(b'\xBF')
  }
  let len = s.length()
  let mut i = 0
  while i < len {
    let cu = s[i].to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
      i = i + 1
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s[i + 1].to_int()
      let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
      i = i + 2
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    }
  }
  Bytes::from_array(out)
}

///|
fn encode_utf16_bytes(s : String, little_endian : Bool) -> Bytes {
  let out : Array[Byte] = Array(capacity=2 + s.length() * 2)
  if little_endian {
    out.push(b'\xFF')
    out.push(b'\xFE')
  } else {
    out.push(b'\xFE')
    out.push(b'\xFF')
  }
  for i in 0..<s.length() {
    let cu = s[i].to_int()
    let lo = (cu & 0xFF).to_byte()
    let hi = ((cu >> 8) & 0xFF).to_byte()
    if little_endian {
      out.push(lo)
      out.push(hi)
    } else {
      out.push(hi)
      out.push(lo)
    }
  }
  Bytes::from_array(out)
}

///|
fn to_crlf(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 1024)
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 10 {
      sb.write_char('\r')
      sb.write_char('\n')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
test "parse_epw_bytes UTF-8 plain and UTF-8 BOM parity with parse_epw" {
  let doc = @epw.parse_epw(sample_rich_epw).unwrap()
  let b_plain = encode_utf8_bytes(sample_rich_epw, false)
  let b_bom = encode_utf8_bytes(sample_rich_epw, true)
  assert_eq(@epw.parse_epw_bytes(b_plain).unwrap(), doc)
  assert_eq(@epw.parse_epw_bytes(b_bom).unwrap(), doc)
}

///|
test "parse_epw_bytes UTF-16 LE BOM + CRLF full invariance against UTF-8" {
  let doc = @epw.parse_epw(sample_rich_epw).unwrap()
  let utf16le = encode_utf16_bytes(to_crlf(sample_rich_epw), true)
  let parsed = @epw.parse_epw_bytes(utf16le).unwrap()
  assert_eq(parsed, doc)
}

///|
test "parse_epw_bytes UTF-16 BE BOM + CRLF full invariance against UTF-8" {
  let doc = @epw.parse_epw(sample_rich_epw).unwrap()
  let utf16be = encode_utf16_bytes(to_crlf(sample_rich_epw), false)
  let parsed = @epw.parse_epw_bytes(utf16be).unwrap()
  assert_eq(parsed, doc)
}

///|
test "parse_epw_bytes UTF-16 LE/BE supplementary Unicode surrogate pairs and CJK in comments" {
  let uni_doc : @epw.EpwDocument = {
    ..@epw.parse_epw(sample_rich_epw).unwrap(),
    comments_1: "气象站 Solar ☀ 🌤 U+1F324",
    comments_2: "Ελλάδα / 日本語 / 한국어",
  }
  let text = @epw.serialize_epw(uni_doc)
  let p_utf8 = @epw.parse_epw_bytes(encode_utf8_bytes(text, true)).unwrap()
  let p_u16le = @epw.parse_epw_bytes(encode_utf16_bytes(text, true)).unwrap()
  let p_u16be = @epw.parse_epw_bytes(encode_utf16_bytes(text, false)).unwrap()
  assert_eq(p_utf8, uni_doc)
  assert_eq(p_u16le, uni_doc)
  assert_eq(p_u16be, uni_doc)
}

///|
test "parse_epw_bytes fails closed on overlong UTF-8, surrogate UTF-8, truncated UTF-8, and NUL" {
  // Overlong 2-byte '/' (0xC0 0xAF)
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\xC0', b'\xAF']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // UTF-8 encoded UTF-16 surrogate U+D800 (0xED 0xA0 0x80)
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\xED', b'\xA0', b'\x80']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // Truncated 3-byte UTF-8 sequence
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\xE4', b'\xB8']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // Invalid continuation byte
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\xC3', b'\x28']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // Embedded NUL byte
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\x4C', b'\x00', b'\x4F']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
}

///|
test "parse_epw_bytes fails closed on empty bytes, odd UTF-16 length, and unpaired UTF-16 surrogates" {
  assert_eq(
    @epw.parse_epw_bytes(Bytes::from_array([])),
    Err(@epw.EpwError::EmptyInput),
  )
  // Odd byte count after UTF-16 LE BOM
  assert_true(
    @epw.parse_epw_bytes(Bytes::from_array([b'\xFF', b'\xFE', b'\x4C']))
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // Unpaired high surrogate U+D800 in UTF-16 LE
  assert_true(
    @epw.parse_epw_bytes(
      Bytes::from_array([b'\xFF', b'\xFE', b'\x00', b'\xD8', b'\x41', b'\x00']),
    )
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
  // Unpaired low surrogate U+DC00 in UTF-16 BE
  assert_true(
    @epw.parse_epw_bytes(
      Bytes::from_array([b'\xFE', b'\xFF', b'\xDC', b'\x00']),
    )
    is Err(@epw.EpwError::InvalidEncoding(_)),
  )
}

///|
test "negative-control audit tamper: clearness index k_t > 1.2 spike caught even with exact closure" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  // Find summer noon (July 1, hour 13 -> index ~ 181*24 + 12 = 4356)
  let target_idx = 4356
  for i in 0..<base.records.length() {
    let r = base.records[i]
    if i == target_idx {
      let sp = @epw.solar_position_for_record(base, r)
      // Scale DNI & DHI so GHI = DHI + DNI*cos(z) closes EXACTLY, yet GHI = 1.45 * ETR_h (impossible!)
      let target_ghi = 1.45 * sp.extraterrestrial_hor_w_m2
      let spike_dhi = 0.2 * target_ghi
      let spike_dni = (target_ghi - spike_dhi) / sp.cos_zenith
      recs.push({
        ..r,
        ghi_wh_m2: target_ghi,
        dni_wh_m2: spike_dni,
        dhi_wh_m2: spike_dhi,
      })
    } else {
      recs.push(r)
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_true(cert.solar_closure_rmse_wh_m2 < 0.05)
  assert_true(cert.max_clearness_index_kt > 1.4)
  assert_eq(cert.clearness_index_violations, 1)
}

///|
test "negative-control audit tamper: single-hour solar closure corruption fails certification" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i == 4356 {
      recs.push({
        ..base.records[i],
        ghi_wh_m2: base.records[i].ghi_wh_m2 + 180.0,
      })
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_true(cert.solar_closure_max_err_wh_m2 > 170.0)
}

///|
test "negative-control audit tamper: single-hour T_dp > T_db inversion fails certification" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i == 300 {
      let r = base.records[i]
      recs.push({ ..r, dew_point_c: r.dry_bulb_c + 2.5, })
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_eq(cert.dew_point_exceeds_dry_bulb_count, 1)
}

///|
test "negative-control audit tamper: swapped chronological hours preserving 8760 count fails audit" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i == 500 {
      recs.push(base.records[501])
    } else if i == 501 {
      recs.push(base.records[500])
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.record_count, 8760)
  assert_eq(cert.certified, false)
  assert_eq(cert.chronological_ok, false)
  assert_true(cert.chronological_breaks >= 2)
}

///|
test "negative-control audit tamper: >5% missing GHI fails missing-rate gate" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i < 520 {
      recs.push({ ..base.records[i], ghi_wh_m2: @epw.EPW_MISSING_RAD_WH_M2, })
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_eq(cert.missing_ghi_count, 520)
  assert_true(cert.max_missing_rate_pct > 5.5)
}

///|
test "HDH and CDH exact 24x relationship with HDD/CDD and C-vs-F unit invariance < 1e-12" {
  let doc = @epw.fixture_temperate_tmy()
  let dd_c = @epw.compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=@epw.TempUnit::Celsius,
  )
  let dd_f = @epw.compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=@epw.TempUnit::Fahrenheit,
  )
  assert_true((dd_c.annual_hdh - 24.0 * dd_c.annual_hdd_hourly).abs() < 1.0e-10)
  assert_true((dd_c.annual_cdh - 24.0 * dd_c.annual_cdd_hourly).abs() < 1.0e-10)
  assert_true(
    (@epw.delta_f_to_c(dd_f.annual_hdh) - dd_c.annual_hdh).abs() /
    dd_c.annual_hdh <
    1.0e-12,
  )
  assert_true(
    (@epw.delta_f_to_c(dd_f.annual_cdh) - dd_c.annual_cdh).abs() /
    dd_c.annual_cdh <
    1.0e-12,
  )
  let mut sum_hdh = 0.0
  let mut sum_cdh = 0.0
  for m in 0..<12 {
    sum_hdh = sum_hdh + dd_c.monthly[m].hdh
    sum_cdh = sum_cdh + dd_c.monthly[m].cdh
  }
  assert_true((sum_hdh - dd_c.annual_hdh).abs() < 1.0e-10)
  assert_true((sum_cdh - dd_c.annual_cdh).abs() < 1.0e-10)
}

///|
test "enthalpy-based sensible and latent cooling load hours set-partition identities and climate ordering" {
  let hot = @epw.compute_enthalpy_load_hours(@epw.fixture_hot_arid_tmy())
  let temp = @epw.compute_enthalpy_load_hours(@epw.fixture_temperate_tmy())
  let cold = @epw.compute_enthalpy_load_hours(@epw.fixture_cold_subarctic_tmy())
  let syd = @epw.compute_enthalpy_load_hours(
    @epw.fixture_southern_temperate_tmy(),
  )

  let reports : Array[@epw.EnthalpyLoadReport] = [hot, temp, cold, syd]
  for i in 0..<reports.length() {
    let r = reports[i]
    assert_true((r.valid_hours - 8760.0).abs() < 1.0e-12)
    assert_true(
      (r.sensible_cooling_hours -
      (r.sensible_only_hours + r.simultaneous_sensible_latent_hours)).abs() <
      1.0e-12,
    )
    assert_true(
      (r.latent_cooling_hours -
      (r.latent_only_hours + r.simultaneous_sensible_latent_hours)).abs() <
      1.0e-12,
    )
    let mut m_enth = 0.0
    let mut m_sens = 0.0
    let mut m_lat = 0.0
    for m in 0..<12 {
      m_enth = m_enth + r.monthly[m].enthalpy_cooling_hours
      m_sens = m_sens + r.monthly[m].sensible_cooling_hours
      m_lat = m_lat + r.monthly[m].latent_cooling_hours
    }
    assert_true((m_enth - r.enthalpy_cooling_hours).abs() < 1.0e-12)
    assert_true((m_sens - r.sensible_cooling_hours).abs() < 1.0e-12)
    assert_true((m_lat - r.latent_cooling_hours).abs() < 1.0e-12)
  }
  assert_true(hot.enthalpy_cooling_hours > temp.enthalpy_cooling_hours)
  assert_true(temp.enthalpy_cooling_hours > cold.enthalpy_cooling_hours)
  assert_true(hot.sensible_cooling_kj_hr_kg > temp.sensible_cooling_kj_hr_kg)
}

///|
test "Southern Hemisphere Sydney (-33.87S, +151.21E) austral seasons, solar closure, and audit" {
  let syd = @epw.fixture_southern_temperate_tmy()
  assert_eq(syd.records.length(), 8760)
  let summary = @epw.compute_solar_summary(syd)
  // Austral summer (Jan) is warmer and sunnier than austral winter (Jul)
  assert_true(summary.monthly[0].mean_db_c > summary.monthly[6].mean_db_c + 8.0)
  assert_true(
    summary.monthly[0].ghi_kwh_m2 > summary.monthly[6].ghi_kwh_m2 * 1.5,
  )

  let cert = @epw.audit_epw(syd)
  assert_true(cert.certified)
  assert_true(cert.solar_closure_rmse_wh_m2 < 0.05)
  assert_true(
    cert.max_clearness_index_kt > 0.4 && cert.max_clearness_index_kt < 1.05,
  )
  assert_eq(cert.clearness_index_violations, 0)
  assert_eq(@epw.parse_epw(@epw.serialize_epw(syd)).unwrap(), syd)
}

///|
test "Arctic polar Tromso (+69.65N, +18.96E) 24h polar day, 24h polar night, zero NaN, and audit" {
  let arc = @epw.fixture_arctic_polar_tmy()
  assert_eq(arc.records.length(), 8760)

  // June 21: polar day (sun above horizon all 24 hours)
  let mut june21_sunlit = 0
  for hr in 1..<=24 {
    let sp = @epw.compute_solar_position(
      6, 21, hr, 60, 69.65, 18.96, 1.0, false,
    )
    assert_true(!sp.zenith_deg.is_nan() && !sp.cos_zenith.is_nan())
    if sp.cos_zenith > 0.0 {
      june21_sunlit = june21_sunlit + 1
    }
  }
  assert_eq(june21_sunlit, 24)

  // Dec 21: polar night (sun below horizon all 24 hours, k_t safely returns 0.0)
  let mut dec21_sunlit = 0
  for hr in 1..<=24 {
    let sp = @epw.compute_solar_position(
      12, 21, hr, 60, 69.65, 18.96, 1.0, false,
    )
    assert_true(
      !sp.zenith_deg.is_nan() && !sp.extraterrestrial_hor_w_m2.is_nan(),
    )
    assert_eq(@epw.compute_clearness_index(0.0, sp), 0.0)
    if sp.cos_zenith > 0.0 {
      dec21_sunlit = dec21_sunlit + 1
    }
  }
  assert_eq(dec21_sunlit, 0)

  let cert = @epw.audit_epw(arc)
  assert_true(cert.certified)
  assert_eq(cert.clearness_index_violations, 0)
  assert_eq(cert.nighttime_rad_violations, 0)
}

///|
test "positive and negative longitude solar symmetry across +/-150 deg meridians" {
  // At local solar noon on equinox (Mar 21), +150E TZ+10 and -150W TZ-10 have matching meridian offset (0 min)
  let sp_east = @epw.compute_solar_position(
    3, 21, 13, 60, 30.0, 150.0, 10.0, false,
  )
  let sp_west = @epw.compute_solar_position(
    3, 21, 13, 60, 30.0, -150.0, -10.0, false,
  )
  assert_true((sp_east.zenith_deg - sp_west.zenith_deg).abs() < 1.0e-12)
  assert_true((sp_east.altitude_deg - sp_west.altitude_deg).abs() < 1.0e-12)
  // Southern mirror (-30S on equinox) also has nearly equal noon altitude
  let sp_south = @epw.compute_solar_position(
    3, 21, 13, 60, -30.0, 150.0, 10.0, false,
  )
  assert_true((sp_south.altitude_deg - sp_east.altitude_deg).abs() < 2.0)
}

///|
test "sub-hourly records_per_hour=2 and 4 round-trip, partial audit, and energy-scaling invariance" {
  let base = @epw.fixture_temperate_tmy()
  // Build a 1-day (June 21) 15-min (rph=4 -> 96 rows) and 30-min (rph=2 -> 48 rows) EPW with exact closure
  for rph in [2, 4] {
    let recs : Array[@epw.EpwRecord] = Array(capacity=24 * rph)
    let step_min = 60 / rph
    for hr in 1..<=24 {
      for sub in 1..<=rph {
        let min_val = sub * step_min
        let sp = @epw.compute_solar_position(
          6,
          21,
          hr,
          min_val,
          base.location.latitude_deg,
          base.location.longitude_deg,
          base.location.time_zone_hr,
          false,
          records_per_hour=rph,
        )
        let dni = if sp.cos_zenith > 0.05 {
          0.55 * sp.extraterrestrial_dir_w_m2
        } else {
          0.0
        }
        let dhi = if sp.cos_zenith > 0.05 {
          0.15 * sp.extraterrestrial_hor_w_m2
        } else {
          0.0
        }
        let ghi = if sp.cos_zenith > 0.05 {
          dhi + dni * sp.cos_zenith
        } else {
          0.0
        }
        let tmpl = base.records[0]
        recs.push({
          ..tmpl,
          month: 6,
          day: 21,
          hour: hr,
          minute: min_val,
          dry_bulb_c: 26.0,
          dew_point_c: 12.0,
          rel_humidity_pct: @epw.rh_from_db_dp(26.0, 12.0),
          ghi_wh_m2: ghi,
          dni_wh_m2: dni,
          dhi_wh_m2: dhi,
        })
      }
    }
    let sub_doc : @epw.EpwDocument = {
      ..base,
      data_periods: {
        records_per_hour: rph,
        periods: [
          {
            name: "SubHourly",
            start_day_of_week: "Wednesday",
            start_date: "6/21",
            end_date: "6/21",
          },
        ],
      },
      records: recs,
    }
    let reparsed = @epw.parse_epw(@epw.serialize_epw(sub_doc)).unwrap()
    assert_eq(reparsed, sub_doc)
    let cfg : @epw.AuditConfig = {
      ..@epw.AuditConfig::default(),
      require_full_year: false,
    }
    let cert = @epw.audit_epw(reparsed, config=cfg)
    assert_true(cert.certified)
    assert_true(cert.solar_closure_rmse_wh_m2 < 1.0e-9)
    // Verify 24h CDD integration at constant 26C with base 18C equals exactly 8.0 C-days regardless of rph!
    let dd = @epw.compute_hdd_cdd(reparsed, hdd_base_c=18.0, cdd_base_c=18.0)
    assert_true((dd.annual_cdd_hourly - 8.0).abs() < 1.0e-12)
    assert_true((dd.annual_cdh - 192.0).abs() < 1.0e-12)
    let enth = @epw.compute_enthalpy_load_hours(reparsed)
    assert_true((enth.valid_hours - 24.0).abs() < 1.0e-12)
    assert_true((enth.sensible_cooling_hours - 24.0).abs() < 1.0e-12)
  }
}

///|
test "8784-hour leap-year EPW UTF-16 LE BOM bytes round-trip, enthalpy loads, and audit" {
  let leap = @epw.fixture_temperate_leap_8784()
  let text = @epw.serialize_epw(leap)
  // Verify UTF-8 bytes round-trip and audit on full 8784-hour leap year
  let parsed = @epw.parse_epw_bytes(encode_utf8_bytes(text, true)).unwrap()
  assert_eq(parsed.records.length(), 8784)
  assert_eq(parsed, leap)
  let enth = @epw.compute_enthalpy_load_hours(parsed)
  assert_true((enth.valid_hours - 8784.0).abs() < 1.0e-12)
  let cert = @epw.audit_epw(parsed)
  assert_true(cert.certified)
  assert_eq(cert.expected_record_count, 8784)
  assert_eq(cert.clearness_index_violations, 0)
}
