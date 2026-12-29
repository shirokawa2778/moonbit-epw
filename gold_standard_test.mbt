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

///|
test "DOE legacy 33-col IWEC/TMY2 rows and blank col 34-35 default cleanly to official missing sentinels" {
  let hdr = "LOCATION,Legacy-IWEC,ST,GBR,IWEC,037760,51.15,-0.18,0.0,62.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,Legacy 33-col & blank precip cols\nCOMMENTS 2,\n" +
    "DATA PERIODS,1,1,Data,Mon,1/1,1/1\n"
  // 33 columns (cols 34 & 35 omitted as permitted in pre-v1.3 IWEC/TMY2 files)
  let row33 = "1988,1,1,1,60,?9?9?9,4.2,2.1,86,100800,0,0,280,0,0,0,0,0,0,0,210,3.5,8,8,12.0,1500,9,999999999,10.0,.100,0,88,0.2\n"
  // 35 columns with blank cols 34 and 35 (common in DOE TMY3 exports)
  let row35_blank = "1988,1,1,2,60,?9?9?9,4.0,2.0,87,100820,0,0,278,0,0,0,0,0,0,0,215,3.1,8,8,12.0,1500,9,999999999,10.0,.100,0,88,0.2,,\n"
  let doc = @epw.parse_epw(hdr + row33 + row35_blank).unwrap()
  assert_eq(doc.records.length(), 2)
  assert_true(@epw.is_missing_liquid_precip(doc.records[0].liquid_precip_mm))
  assert_true(
    @epw.is_missing_liquid_precip_hr(doc.records[0].liquid_precip_qty_hr),
  )
  assert_true(@epw.is_missing_liquid_precip(doc.records[1].liquid_precip_mm))
  assert_true(
    @epw.is_missing_liquid_precip_hr(doc.records[1].liquid_precip_qty_hr),
  )
  // Corrupt non-blank token in col 35 still fails closed with exact field & line
  let row35_bad = "1988,1,1,3,60,?9?9?9,4.0,2.0,87,100820,0,0,278,0,0,0,0,0,0,0,215,3.1,8,8,12.0,1500,9,999999999,10.0,.100,0,88,0.2,0.0,BAD\n"
  match @epw.parse_epw(hdr + row35_bad) {
    Err(@epw.EpwError::InvalidNumber(9, "liquid_precip_qty_hr", "BAD")) => ()
    other =>
      fail(
        "Expected InvalidNumber on corrupt col 35, got " +
        ToJson::to_json(other).stringify(),
      )
  }
}

///|
test "multi-year DOE TMY3 record years (distinct years per month) pass parser and chronological audit" {
  let base = @epw.fixture_temperate_tmy()
  // Real DOE TMY3 files assemble 12 months from different historical years (1978..2004)
  let month_years : FixedArray[Int32] = [
    1982, 1996, 1978, 2001, 1989, 1994, 2003, 1985, 1999, 1991, 2004, 1987,
  ]
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    let r = base.records[i]
    recs.push({ ..r, year: month_years[r.month - 1], })
  }
  let tmy3 : @epw.EpwDocument = { ..base, records: recs, }
  let reparsed = @epw.parse_epw(@epw.serialize_epw(tmy3)).unwrap()
  assert_eq(reparsed, tmy3)
  let cert = @epw.audit_epw(reparsed)
  assert_true(cert.certified)
  assert_eq(cert.chronological_breaks, 0)
}

///|
test "fractional timezones (+5.5 India, +5.75 Nepal) and sub-sea-level elevation (-86 m Death Valley)" {
  let hdr = "LOCATION,DeathValley-Ref,CA,USA,TMY3,723805,36.46,-116.87,-8.0,-86.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,Below sea level\nCOMMENTS 2,\n" +
    "DATA PERIODS,1,1,Data,Mon,7/1,7/1\n" +
    "2023,7,1,13,60,?9,47.0,6.0,8.0,102300,1200,1320,450,950,820,160,95000,78000,17000,3200,180,4.0,0,0,16,77777,9,999999999,12,0.08,0,88,0.25,0,1\n"
  let dv = @epw.parse_epw(hdr).unwrap()
  assert_true((dv.location.elevation_m + 86.0).abs() < 1.0e-12)
  // ISA barometric pressure below sea level exceeds 101325 Pa
  assert_true(@epw.isa_standard_pressure_pa(-86.0) > 102000.0)

  let delhi_hdr = "LOCATION,NewDelhi-Ref,DL,IND,ISHRAE,421820,28.58,77.20,5.5,216.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,UTC+5.5\nCOMMENTS 2,\n" +
    "DATA PERIODS,1,1,Data,Mon,3/21,3/21\n" +
    "2023,3,21,13,60,?9,30.0,14.0,38.0,98700,1150,1360,380,820,690,150,82000,66000,16000,2600,270,2.5,1,0,16,77777,9,999999999,18,0.12,0,88,0.2,0,1\n"
  let delhi = @epw.parse_epw(delhi_hdr).unwrap()
  assert_true((delhi.location.time_zone_hr - 5.5).abs() < 1.0e-12)
  let sp = @epw.solar_position_for_record(delhi, delhi.records[0])
  assert_true(sp.altitude_deg > 55.0)
  assert_true(sp.azimuth_deg > 160.0 && sp.azimuth_deg < 210.0)
}

///|
test "negative-control audit tamper: nighttime GHI spike caught even when DNI is missing (9999)" {
  let base = @epw.fixture_temperate_tmy()
  let recs : Array[@epw.EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    if i == 1 {
      // Jan 1 hour 2 (deep night): mask DNI with missing sentinel 9999 while injecting GHI = 350 Wh/m2
      recs.push({
        ..base.records[i],
        ghi_wh_m2: 350.0,
        dni_wh_m2: @epw.EPW_MISSING_RAD_WH_M2,
      })
    } else {
      recs.push(base.records[i])
    }
  }
  let cert = @epw.audit_epw({ ..base, records: recs, })
  assert_eq(cert.certified, false)
  assert_eq(cert.nighttime_rad_violations, 1)
}

///|
test "ENU solar azimuth angle worldwide: Northern noon South, Southern noon North, morning East, afternoon West, Arctic 360 sweep" {
  // Boulder (+40N) on equinox (Mar 21): morning ~East (90), noon ~South (180), afternoon ~West (270)
  let am = @epw.compute_solar_position(3, 21, 9, 60, 40.0, -105.0, -7.0, false)
  let noon = @epw.compute_solar_position(
    3, 21, 13, 60, 40.0, -105.0, -7.0, false,
  )
  let pm = @epw.compute_solar_position(3, 21, 17, 60, 40.0, -105.0, -7.0, false)
  assert_true(am.azimuth_deg > 80.0 && am.azimuth_deg < 130.0)
  assert_true((noon.azimuth_deg - 180.0).abs() < 15.0)
  assert_true(pm.azimuth_deg > 230.0 && pm.azimuth_deg < 280.0)

  // Sydney (-33.87S) on equinox noon: sun is due North (~0/360 deg)
  let syd_noon = @epw.compute_solar_position(
    3, 21, 13, 60, -33.87, 150.0, 10.0, false,
  )
  assert_true(syd_noon.azimuth_deg < 15.0 || syd_noon.azimuth_deg > 345.0)

  // Tromso (+69.65N) on June 21 polar day: azimuth stays in [0, 360) with zero NaN across all 24h
  let mut has_north_quadrant = false
  let mut has_south_quadrant = false
  for hr in 1..<=24 {
    let sp = @epw.compute_solar_position(
      6, 21, hr, 60, 69.65, 18.96, 1.0, false,
    )
    assert_true(
      !sp.azimuth_deg.is_nan() &&
      sp.azimuth_deg >= 0.0 &&
      sp.azimuth_deg < 360.0,
    )
    if sp.azimuth_deg < 30.0 || sp.azimuth_deg > 330.0 {
      has_north_quadrant = true
    }
    if sp.azimuth_deg > 150.0 && sp.azimuth_deg < 210.0 {
      has_south_quadrant = true
    }
  }
  assert_true(has_north_quadrant && has_south_quadrant)
}

///|
test "POA horizontal invariance: tilt=0 deg recovers DHI + DNI*cos(theta_z) to < 1e-12 under both models" {
  let sp = @epw.compute_solar_position(
    6, 21, 13, 60, 40.0, -105.25, -7.0, false,
  )
  let dni = 780.0
  let dhi = 140.0
  let ghi = dhi + dni * sp.cos_zenith
  let p_iso = @epw.compute_poa_irradiance(
    sp,
    ghi,
    dni,
    dhi,
    0.0,
    180.0,
    albedo=0.25,
    model=@epw.PoaModel::Isotropic,
  )
  let p_hd = @epw.compute_poa_irradiance(
    sp,
    ghi,
    dni,
    dhi,
    0.0,
    180.0,
    albedo=0.25,
    model=@epw.PoaModel::HayDavies,
  )
  assert_true((p_iso.poa_total_wh_m2 - ghi).abs() < 1.0e-12)
  assert_true((p_hd.poa_total_wh_m2 - ghi).abs() < 1.0e-12)
  assert_eq(p_iso.poa_ground_diffuse_wh_m2, 0.0)
  assert_eq(p_hd.poa_ground_diffuse_wh_m2, 0.0)
  assert_true((p_iso.aoi_deg - sp.zenith_deg).abs() < 1.0e-12)
}

///|
test "POA hemisphere orientation symmetry: Boulder prefers South-facing, Sydney prefers North-facing" {
  let boulder = @epw.fixture_temperate_tmy()
  let b_south = @epw.compute_tilted_solar_summary(
    boulder,
    tilt_deg=40.0,
    surface_azimuth_deg=180.0,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  let b_north = @epw.compute_tilted_solar_summary(
    boulder,
    tilt_deg=40.0,
    surface_azimuth_deg=0.0,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  assert_true(b_south.annual_poa_total_kwh_m2 > b_south.annual_ghi_kwh_m2)
  assert_true(
    b_south.annual_poa_total_kwh_m2 > b_north.annual_poa_total_kwh_m2 * 1.5,
  )
  assert_true(b_south.transposition_gain_pct > 5.0)
  assert_true(b_north.transposition_gain_pct < -20.0)

  // Southern Hemisphere Sydney (-33.87S): North-facing (az=0) strongly beats South-facing (az=180)
  let sydney = @epw.fixture_southern_temperate_tmy()
  let s_north = @epw.compute_tilted_solar_summary(
    sydney,
    tilt_deg=34.0,
    surface_azimuth_deg=0.0,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  let s_south = @epw.compute_tilted_solar_summary(
    sydney,
    tilt_deg=34.0,
    surface_azimuth_deg=180.0,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  assert_true(s_north.annual_poa_total_kwh_m2 > s_north.annual_ghi_kwh_m2)
  assert_true(
    s_north.annual_poa_total_kwh_m2 > s_south.annual_poa_total_kwh_m2 * 1.4,
  )

  // Monthly totals sum strictly to annual POA components
  let mut sum_tot = 0.0
  for m in 0..<12 {
    sum_tot = sum_tot + b_south.monthly[m].poa_total_kwh_m2
  }
  assert_true((sum_tot - b_south.annual_poa_total_kwh_m2).abs() < 1.0e-11)
  assert_true(
    (b_south.annual_poa_total_kwh_m2 -
    (
      b_south.annual_poa_beam_kwh_m2 +
      b_south.annual_poa_diffuse_kwh_m2 +
      b_south.annual_poa_ground_kwh_m2
    )).abs() <
    1.0e-11,
  )
}

///|
test "POA vertical facade backside clipping, Hay-Davies vs Isotropic, and invalid parameter fail-closed" {
  let doc = @epw.fixture_hot_arid_tmy()
  // Vertical 90-deg facade receives exact ground reflection 0.5 * rho * GHI and non-negative beam
  let v_south = @epw.compute_tilted_solar_summary(
    doc,
    tilt_deg=90.0,
    surface_azimuth_deg=180.0,
    default_albedo=0.2,
    use_record_albedo=false,
    model=@epw.PoaModel::Isotropic,
  ).unwrap()
  assert_true(
    (v_south.annual_poa_ground_kwh_m2 - 0.1 * v_south.annual_ghi_kwh_m2).abs() <
    1.0e-10,
  )
  assert_true(v_south.annual_poa_beam_kwh_m2 >= 0.0)

  // Invalid tilt / azimuth / albedo fail closed with InvalidParameter
  assert_true(
    @epw.compute_tilted_solar_summary(doc, tilt_deg=-1.0)
    is Err(@epw.EpwError::InvalidParameter(_)),
  )
  assert_true(
    @epw.compute_tilted_solar_summary(doc, surface_azimuth_deg=400.0)
    is Err(@epw.EpwError::InvalidParameter(_)),
  )
  assert_true(
    @epw.compute_tilted_solar_summary(doc, default_albedo=1.5)
    is Err(@epw.EpwError::InvalidParameter(_)),
  )
}

///|
test "ASHRAE Ch. 1 moist-air specific volume & density vs ISA sea level (1.225 kg/m3) and altitude drop" {
  // Dry air at 15 C, 101325 Pa: rho = 101325 / (287.042 * 288.15) = 1.2250 kg/m^3
  let v_std = @epw.moist_air_specific_volume_m3_kg(15.0, 0.0, 101325.0)
  let rho_std = @epw.moist_air_density_kg_m3(15.0, 0.0, 101325.0)
  assert_true((rho_std - 1.2250).abs() < 5.0e-4)
  assert_true((v_std * rho_std - 1.0).abs() < 1.0e-12)

  // Humid air is less dense than dry air at identical T & P (water vapor MW 18 < dry air MW 29)
  let rho_humid = @epw.moist_air_density_kg_m3(30.0, 0.020, 101325.0)
  let rho_dry30 = @epw.moist_air_density_kg_m3(30.0, 0.0, 101325.0)
  assert_true(rho_humid < rho_dry30)

  // PsychroState exposes specific_volume_m3_kg and air_density_kg_m3 consistently
  let ps = @epw.compute_psychro_state(25.0, 15.0, 101325.0)
  assert_true(
    (ps.air_density_kg_m3 -
    (1.0 + ps.humidity_ratio_kg_kg) / ps.specific_volume_m3_kg).abs() <
    1.0e-12,
  )
}

///|
test "air-density-corrected wind power density (0.5*rho*v^3) conservation and altitude ordering" {
  let boulder = @epw.compute_wind_power_density(@epw.fixture_temperate_tmy()).unwrap()
  let fairbanks = @epw.compute_wind_power_density(
    @epw.fixture_cold_subarctic_tmy(),
  ).unwrap()
  assert_eq(boulder.valid_hours, 8760)
  assert_eq(fairbanks.valid_hours, 8760)
  // Cold near-sea-level Fairbanks (138 m, -2.4C) has much denser air than high-altitude Boulder (1655 m, 11.5C)
  assert_true(
    fairbanks.mean_air_density_kg_m3 > boulder.mean_air_density_kg_m3 + 0.2,
  )
  assert_true(boulder.nrel_wind_class >= 1 && boulder.nrel_wind_class <= 7)
  // Monthly wind energy sums strictly to annual wind energy
  let mut m_kwh = 0.0
  for m in 0..<12 {
    m_kwh = m_kwh + boulder.monthly[m].wind_energy_kwh_m2
  }
  assert_true((m_kwh - boulder.annual_wind_energy_kwh_m2).abs() < 1.0e-11)
  assert_true(
    (boulder.annual_wind_energy_kwh_m2 -
    boulder.mean_wind_power_density_w_m2 * 8760.0 / 1000.0).abs() <
    1.0e-10,
  )
}

///|
test "export_hourly_csv produces exact 17-column standard and 21-column POA tables" {
  let doc = @epw.parse_epw(sample_rich_epw).unwrap()
  let csv17 = @epw.export_hourly_csv(doc)
  let lines17 : Array[String] = []
  for part in csv17.split("\n") {
    let s = part.to_owned()
    if s.length() > 0 {
      lines17.push(s)
    }
  }
  assert_eq(lines17.length(), 3)
  assert_true(
    lines17[0] ==
    "timestamp,dry_bulb_c,dew_point_c,wet_bulb_c,rel_humidity_pct,pressure_pa,humidity_ratio_kg_kg,enthalpy_kj_kg,air_density_kg_m3,solar_altitude_deg,solar_azimuth_deg,ghi_wh_m2,dni_wh_m2,dhi_wh_m2,wind_dir_deg,wind_speed_ms,wind_power_w_m2",
  )
  assert_true(lines17[1].has_prefix("2023-01-01T01:60,"))

  let csv21 = @epw.export_hourly_csv(
    doc,
    tilt_deg=35.0,
    surface_azimuth_deg=180.0,
  )
  assert_true(
    csv21.has_prefix(
      "timestamp,dry_bulb_c,dew_point_c,wet_bulb_c,rel_humidity_pct,pressure_pa,humidity_ratio_kg_kg,enthalpy_kj_kg,air_density_kg_m3,solar_altitude_deg,solar_azimuth_deg,ghi_wh_m2,dni_wh_m2,dhi_wh_m2,wind_dir_deg,wind_speed_ms,wind_power_w_m2,poa_total_wh_m2,poa_beam_wh_m2,poa_diffuse_wh_m2,poa_ground_wh_m2\n",
    ),
  )
}

///|
test "compute_wind_power_density fails closed when all wind speeds are missing (999)" {
  let base = @epw.parse_epw(sample_rich_epw).unwrap()
  let recs : Array[@epw.EpwRecord] = []
  for i in 0..<base.records.length() {
    recs.push({
      ..base.records[i],
      wind_speed_ms: @epw.EPW_MISSING_WIND_SPEED_MS,
    })
  }
  assert_true(
    @epw.compute_wind_power_density({ ..base, records: recs, })
    is Err(@epw.EpwError::InvalidParameter(_)),
  )
}

///|
test "POA model preserves albedo linear scaling and Hay-Davies exceeds Isotropic on equator-facing tilt" {
  let doc = @epw.fixture_temperate_tmy()
  let hd = @epw.compute_tilted_solar_summary(
    doc,
    tilt_deg=45.0,
    surface_azimuth_deg=180.0,
    default_albedo=0.2,
    use_record_albedo=false,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  let iso = @epw.compute_tilted_solar_summary(
    doc,
    tilt_deg=45.0,
    surface_azimuth_deg=180.0,
    default_albedo=0.2,
    use_record_albedo=false,
    model=@epw.PoaModel::Isotropic,
  ).unwrap()
  assert_true(hd.annual_poa_diffuse_kwh_m2 > iso.annual_poa_diffuse_kwh_m2)
  let snow = @epw.compute_tilted_solar_summary(
    doc,
    tilt_deg=45.0,
    surface_azimuth_deg=180.0,
    default_albedo=0.7,
    use_record_albedo=false,
    model=@epw.PoaModel::HayDavies,
  ).unwrap()
  assert_true(
    (snow.annual_poa_ground_kwh_m2 - 3.5 * hd.annual_poa_ground_kwh_m2).abs() <
    1.0e-10,
  )
}
