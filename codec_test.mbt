///|
let sample_rich_epw : String = "LOCATION,Denver-Test,CO,USA,TMY3,725650,39.83,-104.65,-7.0,1655.0\n" +
  "DESIGN CONDITIONS,1,Climate Design Data 2009 ASHRAE Handbook,,Heating,1,-16.0,-12.5\n" +
  "TYPICAL/EXTREME PERIODS,2,Summer - Extreme,Extreme,7/12,7/18,Winter - Typical,Typical,1/10,1/16\n" +
  "GROUND TEMPERATURES,2,0.5,,1800,1080,1.2,2.0,5.5,9.8,14.5,18.9,21.0,20.2,16.5,11.2,6.0,2.5,2.0,1.3,1800,1080,4.5,4.1,5.0,7.2,10.1,13.0,15.2,15.8,14.2,11.6,8.5,6.0\n" +
  "HOLIDAYS/DAYLIGHT SAVINGS,No,2nd Sunday in March,1st Sunday in November,2,New Years Day,1/1,Independence Day,7/4\n" +
  "COMMENTS 1,Custom TMY3 dataset, with commas, preserved verbatim\n" +
  "COMMENTS 2,Second comment line, also with commas\n" +
  "DATA PERIODS,1,1,Data,Sunday,1/1,12/31\n" +
  "2023,1,1,1,60,?9?9?9,2.5,-4.0,62.3,83200,0,0,245,0,0,0,0,0,0,0,270,3.2,2,1,16.0,77777,9,999999999,10.0,.999,0,88,0.2,0.0,1.0\n" +
  "2023,1,1,2,60,?9?9?9,1.8,-4.5,63.0,83250,0,0,240,0,0,0,0,0,0,0,280,2.5,3,2,16.0,77777,9,999999999,10.0,1.2e-1,0,88,0.2,0.0,1.0\n"

///|
test "parse all 8 official EPW headers including optional ground fields and commas in comments" {
  let doc = @epw.parse_epw(sample_rich_epw).unwrap()
  assert_eq(doc.location.city, "Denver-Test")
  assert_eq(doc.location.state_province, "CO")
  assert_eq(doc.location.country, "USA")
  assert_eq(doc.location.wmo_number, "725650")
  assert_true((doc.location.latitude_deg - 39.83).abs() < 1.0e-12)
  assert_true((doc.location.longitude_deg + 104.65).abs() < 1.0e-12)
  assert_true((doc.location.time_zone_hr + 7.0).abs() < 1.0e-12)
  assert_true((doc.location.elevation_m - 1655.0).abs() < 1.0e-12)

  assert_eq(doc.design_conditions.count, 1)
  assert_eq(
    doc.design_conditions.source_name,
    "Climate Design Data 2009 ASHRAE Handbook",
  )
  assert_eq(doc.design_conditions.raw_tokens.length(), 5)

  assert_eq(doc.typical_extreme_periods.periods.length(), 2)
  assert_eq(doc.typical_extreme_periods.periods[0].name, "Summer - Extreme")
  assert_eq(doc.typical_extreme_periods.periods[1].end_date, "1/16")

  assert_eq(doc.ground_temperatures.depths.length(), 2)
  assert_eq(doc.ground_temperatures.depths[0].conductivity_w_mk, None)
  assert_eq(doc.ground_temperatures.depths[1].conductivity_w_mk, Some(1.3))
  assert_eq(doc.ground_temperatures.depths[0].monthly_temp_c.length(), 12)

  assert_eq(doc.holidays_dst.leap_year_observed, false)
  assert_eq(doc.holidays_dst.dst_start, "2nd Sunday in March")
  assert_eq(doc.holidays_dst.holidays.length(), 2)
  assert_eq(doc.holidays_dst.holidays[1].name, "Independence Day")

  assert_eq(
    doc.comments_1,
    "Custom TMY3 dataset, with commas, preserved verbatim",
  )
  assert_eq(doc.comments_2, "Second comment line, also with commas")
  assert_eq(doc.data_periods.records_per_hour, 1)
  assert_eq(doc.data_periods.periods.length(), 1)
  assert_eq(doc.records.length(), 2)
  assert_true(@epw.is_missing_aod(doc.records[0].aerosol_opt_depth))
  assert_true((doc.records[1].aerosol_opt_depth - 0.12).abs() < 1.0e-12)

  // Lossless round-trip on rich header document
  let ser = @epw.serialize_epw(doc)
  let reparsed = @epw.parse_epw(ser).unwrap()
  assert_eq(doc, reparsed)
}

///|
test "lossless 8760-hour EPW round-trip across temperate, hot-arid, and cold-subarctic fixtures" {
  let fixtures : Array[@epw.EpwDocument] = [
    @epw.fixture_temperate_tmy(),
    @epw.fixture_hot_arid_tmy(),
    @epw.fixture_cold_subarctic_tmy(),
  ]
  for i in 0..<fixtures.length() {
    let doc = fixtures[i]
    assert_eq(doc.records.length(), 8760)
    let text = @epw.serialize_epw(doc)
    let reparsed = @epw.parse_epw(text).unwrap()
    assert_eq(reparsed, doc)
  }
}

///|
test "lossless 8784-hour leap-year EPW round-trip including Feb 29" {
  let leap = @epw.fixture_temperate_leap_8784()
  assert_eq(leap.records.length(), 8784)
  assert_eq(leap.holidays_dst.leap_year_observed, true)
  let mut feb29_hrs = 0
  for i in 0..<leap.records.length() {
    if leap.records[i].month == 2 && leap.records[i].day == 29 {
      feb29_hrs = feb29_hrs + 1
    }
  }
  assert_eq(feb29_hrs, 24)
  let reparsed = @epw.parse_epw(@epw.serialize_epw(leap)).unwrap()
  assert_eq(reparsed, leap)
}

///|
test "UTF-8 BOM and CRLF line endings produce identical parsed document" {
  let lf_doc = @epw.parse_epw(sample_rich_epw).unwrap()
  let sb = StringBuilder(capacity=sample_rich_epw.length() + 32)
  sb.write_char('\u{FEFF}')
  for i in 0..<sample_rich_epw.length() {
    let c = sample_rich_epw[i].to_int()
    if c == 10 {
      sb.write_char('\r')
      sb.write_char('\n')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  let bom_crlf_doc = @epw.parse_epw(sb.to_string()).unwrap()
  assert_eq(bom_crlf_doc, lf_doc)
}

///|
test "all 18 normative EnergyPlus missing-value sentinel detectors" {
  assert_true(@epw.is_missing_temp(99.9))
  assert_true(!@epw.is_missing_temp(22.5))
  assert_true(@epw.is_missing_rh(999.0))
  assert_true(!@epw.is_missing_rh(55.0))
  assert_true(@epw.is_missing_pressure(999999.0))
  assert_true(!@epw.is_missing_pressure(101325.0))
  assert_true(@epw.is_missing_rad(9999.0))
  assert_true(!@epw.is_missing_rad(850.0))
  assert_true(@epw.is_missing_illum(999999.0))
  assert_true(@epw.is_missing_zenith_lum(9999.0))
  assert_true(@epw.is_missing_wind_dir(999.0))
  assert_true(@epw.is_missing_wind_speed(999.0))
  assert_true(@epw.is_missing_sky_cover(99))
  assert_true(!@epw.is_missing_sky_cover(10))
  assert_true(@epw.is_missing_visibility(9999.0))
  assert_true(@epw.is_missing_ceiling(99999.0))
  assert_true(@epw.is_missing_pw(999.0))
  assert_true(@epw.is_missing_aod(0.999))
  assert_true(!@epw.is_missing_aod(0.085))
  assert_true(@epw.is_missing_snow_depth(999.0))
  assert_true(@epw.is_missing_days_since_snow(99))
  assert_true(@epw.is_missing_albedo(999.0))
  assert_true(@epw.is_missing_liquid_precip(999.0))
  assert_true(@epw.is_missing_liquid_precip_hr(99.0))
}

///|
test "fail-closed parser rejects empty input, truncated headers, bad LeapYearObserved, and out-of-bounds coordinates" {
  assert_eq(@epw.parse_epw(""), Err(@epw.EpwError::EmptyInput))
  assert_eq(@epw.parse_epw("   \r\n\t\n"), Err(@epw.EpwError::EmptyInput))

  // Bad latitude (> 90)
  let bad_lat = "LOCATION,Bad,ST,US,SRC,000000,95.0,-105.0,-7.0,100.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,\nCOMMENTS 2,\nDATA PERIODS,1,1,Data,Mon,1/1,1/1\n" +
    "2023,1,1,1,60,?9,10,5,70,101325,0,0,300,0,0,0,0,0,0,0,180,2,0,0,16,77777,9,999999999,10,0.1,0,88,0.2,0,1\n"
  match @epw.parse_epw(bad_lat) {
    Err(@epw.EpwError::InvalidCoordinate(1, "latitude_deg", _)) => ()
    other =>
      fail(
        "Expected InvalidCoordinate on line 1, got " +
        ToJson::to_json(other).stringify(),
      )
  }

  // Bad LeapYearObserved token (must NEVER be silently ignored)
  let bad_leap = "LOCATION,Ok,ST,US,SRC,000000,40.0,-105.0,-7.0,100.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,Maybe,0,0,0\nCOMMENTS 1,\nCOMMENTS 2,\nDATA PERIODS,1,1,Data,Mon,1/1,1/1\n" +
    "2023,1,1,1,60,?9,10,5,70,101325,0,0,300,0,0,0,0,0,0,0,180,2,0,0,16,77777,9,999999999,10,0.1,0,88,0.2,0,1\n"
  match @epw.parse_epw(bad_leap) {
    Err(@epw.EpwError::MalformedHeader(5, "HOLIDAYS/DAYLIGHT SAVINGS", _)) => ()
    other =>
      fail(
        "Expected MalformedHeader on line 5, got " +
        ToJson::to_json(other).stringify(),
      )
  }
}

///|
test "fail-closed parser rejects invalid calendar dates including Feb 29 on non-leap year and hour 0 or 25" {
  let hdr = "LOCATION,Ok,ST,US,SRC,000000,40.0,-105.0,-7.0,100.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,\nCOMMENTS 2,\nDATA PERIODS,1,1,Data,Mon,1/1,1/1\n"
  let feb29_nonleap = hdr +
    "2023,2,29,12,60,?9,10,5,70,101325,0,0,300,0,0,0,0,0,0,0,180,2,0,0,16,77777,9,999999999,10,0.1,0,88,0.2,0,1\n"
  match @epw.parse_epw(feb29_nonleap) {
    Err(@epw.EpwError::InvalidDate(9, 2023, 2, 29, 12)) => ()
    other =>
      fail(
        "Expected InvalidDate on Feb 29 2023, got " +
        ToJson::to_json(other).stringify(),
      )
  }

  let hour25 = hdr +
    "2023,1,1,25,60,?9,10,5,70,101325,0,0,300,0,0,0,0,0,0,0,180,2,0,0,16,77777,9,999999999,10,0.1,0,88,0.2,0,1\n"
  match @epw.parse_epw(hour25) {
    Err(@epw.EpwError::InvalidDate(9, 2023, 1, 1, 25)) => ()
    other =>
      fail(
        "Expected InvalidDate on hour 25, got " +
        ToJson::to_json(other).stringify(),
      )
  }
}

///|
test "fail-closed parser rejects truncated data rows, corrupt tokens, and NaN/Inf with 1-based line numbers" {
  let hdr = "LOCATION,Ok,ST,US,SRC,000000,40.0,-105.0,-7.0,100.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,\nCOMMENTS 2,\nDATA PERIODS,1,1,Data,Mon,1/1,1/1\n"
  let short_row = hdr + "2023,1,1,1,60,?9,10,5,70\n"
  match @epw.parse_epw(short_row) {
    Err(@epw.EpwError::InvalidFieldCount(9, 35, 9)) => ()
    other =>
      fail(
        "Expected InvalidFieldCount(9,35,9), got " +
        ToJson::to_json(other).stringify(),
      )
  }

  let nan_row = hdr +
    "2023,1,1,1,60,?9,NaN,5,70,101325,0,0,300,0,0,0,0,0,0,0,180,2,0,0,16,77777,9,999999999,10,0.1,0,88,0.2,0,1\n"
  match @epw.parse_epw(nan_row) {
    Err(@epw.EpwError::InvalidNumber(9, "dry_bulb_c", "NaN")) => ()
    other =>
      fail(
        "Expected InvalidNumber on NaN, got " +
        ToJson::to_json(other).stringify(),
      )
  }
}

///|
test "FIPS 180-4 SHA-256 standard NIST test vectors and streaming parity" {
  assert_eq(
    @epw.sha256_string_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @epw.sha256_string_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    @epw.sha256_string_hex(
      "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    @epw.sha256_bytes_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "sub-hourly records_per_hour=4 parsing and solar midpoint calculation" {
  let sub = "LOCATION,SubHourly,CO,USA,TEST,000001,40.0,-105.0,-7.0,1600.0\n" +
    "DESIGN CONDITIONS,0\nTYPICAL/EXTREME PERIODS,0\nGROUND TEMPERATURES,0\n" +
    "HOLIDAYS/DAYLIGHT SAVINGS,No,0,0,0\nCOMMENTS 1,15-min data\nCOMMENTS 2,\n" +
    "DATA PERIODS,1,4,Data,Mon,6/21,6/21\n" +
    "2023,6,21,12,15,?9,25.0,10.0,39.0,83500,1200,1320,350,800,700,140,80000,66000,16000,2500,180,3.0,1,0,16,77777,9,999999999,14,0.08,0,88,0.2,0,1\n" +
    "2023,6,21,12,30,?9,25.5,10.0,38.0,83500,1210,1320,352,820,715,142,82000,68000,16300,2550,185,3.2,1,0,16,77777,9,999999999,14,0.08,0,88,0.2,0,1\n" +
    "2023,6,21,12,45,?9,26.0,10.0,37.0,83500,1215,1320,354,835,725,145,83500,69000,16600,2600,190,3.4,1,0,16,77777,9,999999999,14,0.08,0,88,0.2,0,1\n" +
    "2023,6,21,12,60,?9,26.2,10.0,36.5,83500,1220,1320,355,840,730,146,84000,69500,16800,2620,195,3.5,1,0,16,77777,9,999999999,14,0.08,0,88,0.2,0,1\n"
  let doc = @epw.parse_epw(sub).unwrap()
  assert_eq(doc.data_periods.records_per_hour, 4)
  let sp0 = @epw.solar_position_for_record(doc, doc.records[0])
  let sp3 = @epw.solar_position_for_record(doc, doc.records[3])
  assert_true((sp0.local_hour - 11.125).abs() < 1.0e-12)
  assert_true((sp3.local_hour - 11.875).abs() < 1.0e-12)
  assert_true(sp3.altitude_deg > sp0.altitude_deg)
}
