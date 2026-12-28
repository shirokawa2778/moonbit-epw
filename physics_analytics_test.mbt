///|
test "Spencer/NOAA solar zenith geometry at equinox equator, summer solstice, and Arctic photoperiod" {
  // Equinox solar noon at equator (0 deg N, 0 deg E, TZ 0): sun near zenith (< 3 deg)
  let eq_noon = @epw.compute_solar_position(3, 21, 13, 60, 0.0, 0.0, 0.0, false)
  assert_true(eq_noon.zenith_deg < 10.0)
  assert_true(eq_noon.cos_zenith > 0.98)

  // Midnight at equator: sun far below horizon
  let eq_mid = @epw.compute_solar_position(3, 21, 1, 60, 0.0, 0.0, 0.0, false)
  assert_true(eq_mid.cos_zenith < -0.95)
  assert_eq(eq_mid.extraterrestrial_hor_w_m2, 0.0)

  // High-latitude Fairbanks (64.82N): summer daylight hours >> winter daylight hours
  let mut summer_day = 0
  let mut winter_day = 0
  for hr in 1..<=24 {
    if @epw.compute_solar_position(6, 21, hr, 60, 64.82, -147.87, -9.0, false).cos_zenith >
      0.0 {
      summer_day = summer_day + 1
    }
    if @epw.compute_solar_position(12, 21, hr, 60, 64.82, -147.87, -9.0, false).cos_zenith >
      0.0 {
      winter_day = winter_day + 1
    }
  }
  assert_true(summer_day >= 20)
  assert_true(winter_day <= 5)
}

///|
test "Magnus-Tetens psychrometric inversion round-trip accuracy < 1e-12" {
  let cases : Array[(Double, Double)] = [
    (-20.0, -25.0),
    (0.0, -5.0),
    (20.0, 12.0),
    (35.0, 18.5),
    (42.0, 10.0),
  ]
  for i in 0..<cases.length() {
    let (db, dp) = cases[i]
    let rh = @epw.rh_from_db_dp(db, dp)
    let dp_back = @epw.dew_point_from_db_rh(db, rh)
    assert_true((dp_back - dp).abs() < 1.0e-12)
  }
  // Saturation vapor pressure at 0 C is exactly 610.94 Pa
  assert_true((@epw.sat_vapor_pressure_pa(0.0) - 610.94).abs() < 1.0e-12)
}

///|
test "exact ASHRAE thermodynamic wet-bulb solver bounds and energy balance residual < 1e-11" {
  let p = 101325.0
  let ps = @epw.compute_psychro_state(35.0, 18.0, p)
  assert_true(ps.wet_bulb_c > ps.dew_point_c && ps.wet_bulb_c < ps.dry_bulb_c)
  // Verify adiabatic saturation residual at solved wet-bulb temperature
  let ws = @epw.humidity_ratio(@epw.sat_vapor_pressure_pa(ps.wet_bulb_c), p)
  let residual = (2501.0 - 2.326 * ps.wet_bulb_c) * ws -
    1.006 * (ps.dry_bulb_c - ps.wet_bulb_c) -
    (2501.0 + 1.86 * ps.dry_bulb_c - 4.186 * ps.wet_bulb_c) *
    ps.humidity_ratio_kg_kg
  assert_true(residual.abs() < 1.0e-11)

  // Saturated air: T_dp == T_db => T_wb == T_db
  let sat = @epw.compute_psychro_state(22.0, 22.0, p)
  assert_true((sat.wet_bulb_c - 22.0).abs() < 1.0e-12)
}

///|
test "ISA barometric pressure standard altitude profile" {
  assert_true((@epw.isa_standard_pressure_pa(0.0) - 101325.0).abs() < 1.0e-9)
  let p_boulder = @epw.isa_standard_pressure_pa(1655.0)
  assert_true(p_boulder > 82000.0 && p_boulder < 84000.0)
  assert_true(
    @epw.isa_standard_pressure_pa(3000.0) <
    @epw.isa_standard_pressure_pa(1000.0),
  )
}

///|
test "HDD/CDD Celsius vs Fahrenheit physical unit invariance < 1e-12" {
  let docs : Array[@epw.EpwDocument] = [
    @epw.fixture_temperate_tmy(),
    @epw.fixture_hot_arid_tmy(),
    @epw.fixture_cold_subarctic_tmy(),
  ]
  for i in 0..<docs.length() {
    let dd_c = @epw.compute_hdd_cdd(
      docs[i],
      hdd_base_c=18.3,
      cdd_base_c=18.3,
      unit=@epw.TempUnit::Celsius,
    )
    let dd_f = @epw.compute_hdd_cdd(
      docs[i],
      hdd_base_c=18.3,
      cdd_base_c=18.3,
      unit=@epw.TempUnit::Fahrenheit,
    )
    assert_true(
      (@epw.delta_f_to_c(dd_f.annual_hdd_hourly) - dd_c.annual_hdd_hourly).abs() /
      (if dd_c.annual_hdd_hourly > 1.0 { dd_c.annual_hdd_hourly } else { 1.0 }) <
      1.0e-12,
    )
    assert_true(
      (@epw.delta_f_to_c(dd_f.annual_cdd_hourly) - dd_c.annual_cdd_hourly).abs() /
      (if dd_c.annual_cdd_hourly > 1.0 { dd_c.annual_cdd_hourly } else { 1.0 }) <
      1.0e-12,
    )
    assert_true(
      (@epw.delta_f_to_c(dd_f.annual_hdd_daily_mean) -
      dd_c.annual_hdd_daily_mean).abs() /
      (if dd_c.annual_hdd_daily_mean > 1.0 {
        dd_c.annual_hdd_daily_mean
      } else {
        1.0
      }) <
      1.0e-12,
    )
    assert_true(
      (@epw.delta_f_to_c(dd_f.annual_cdd_daily_mean) -
      dd_c.annual_cdd_daily_mean).abs() /
      (if dd_c.annual_cdd_daily_mean > 1.0 {
        dd_c.annual_cdd_daily_mean
      } else {
        1.0
      }) <
      1.0e-12,
    )
  }
}

///|
test "cross-climate physical ordering across subarctic, temperate, and hot-arid climates" {
  let cold = @epw.fixture_cold_subarctic_tmy()
  let temp = @epw.fixture_temperate_tmy()
  let hot = @epw.fixture_hot_arid_tmy()

  let dd_cold = @epw.compute_hdd_cdd(cold)
  let dd_temp = @epw.compute_hdd_cdd(temp)
  let dd_hot = @epw.compute_hdd_cdd(hot)
  assert_true(dd_cold.annual_hdd_hourly > dd_temp.annual_hdd_hourly)
  assert_true(dd_temp.annual_hdd_hourly > dd_hot.annual_hdd_hourly)
  assert_true(dd_hot.annual_cdd_hourly > dd_temp.annual_cdd_hourly)
  assert_true(dd_temp.annual_cdd_hourly > dd_cold.annual_cdd_hourly)

  let s_cold = @epw.compute_solar_summary(cold)
  let s_temp = @epw.compute_solar_summary(temp)
  let s_hot = @epw.compute_solar_summary(hot)
  assert_true(s_hot.annual_ghi_kwh_m2 > s_temp.annual_ghi_kwh_m2)
  assert_true(s_temp.annual_ghi_kwh_m2 > s_cold.annual_ghi_kwh_m2)
}

///|
test "ASHRAE climatic design day percentile monotonicity and MCWB <= dry-bulb" {
  let d = @epw.compute_design_days(@epw.fixture_hot_arid_tmy()).unwrap()
  assert_eq(d.valid_hours, 8760)
  assert_true(d.extreme_min_db_c <= d.heating_996_db_c)
  assert_true(d.heating_996_db_c <= d.heating_990_db_c)
  assert_true(d.heating_990_db_c <= d.annual_mean_db_c)
  assert_true(d.annual_mean_db_c <= d.cooling_20_db_c)
  assert_true(d.cooling_20_db_c <= d.cooling_10_db_c)
  assert_true(d.cooling_10_db_c <= d.cooling_04_db_c)
  assert_true(d.cooling_04_db_c <= d.extreme_max_db_c)
  assert_true(d.cooling_04_mcwb_c < d.cooling_04_db_c)
  assert_true(d.cooling_10_mcwb_c < d.cooling_10_db_c)
  assert_true(d.cooling_20_mcwb_c < d.cooling_20_db_c)
  assert_true(d.mean_diurnal_range_c > 10.0)
}

///|
test "monthly solar irradiation sums strictly to annual totals and peak sun hours" {
  let s = @epw.compute_solar_summary(@epw.fixture_temperate_tmy())
  assert_eq(s.monthly.length(), 12)
  let mut sum_ghi = 0.0
  let mut sum_dni = 0.0
  let mut sum_dhi = 0.0
  let mut sum_rec = 0
  for m in 0..<12 {
    sum_ghi = sum_ghi + s.monthly[m].ghi_kwh_m2
    sum_dni = sum_dni + s.monthly[m].dni_kwh_m2
    sum_dhi = sum_dhi + s.monthly[m].dhi_kwh_m2
    sum_rec = sum_rec + s.monthly[m].record_count
  }
  assert_eq(sum_rec, 8760)
  assert_true((sum_ghi - s.annual_ghi_kwh_m2).abs() < 1.0e-11)
  assert_true((sum_dni - s.annual_dni_kwh_m2).abs() < 1.0e-11)
  assert_true((sum_dhi - s.annual_dhi_kwh_m2).abs() < 1.0e-11)
  assert_true(
    (s.daily_peak_sun_hours - s.annual_ghi_kwh_m2 / 365.0).abs() < 1.0e-12,
  )
}

///|
test "16-sector wind rose bin conservation and North boundary angle wrapping" {
  let wr = @epw.compute_wind_rose(@epw.fixture_temperate_tmy()).unwrap()
  assert_eq(wr.sectors.length(), 16)
  assert_eq(wr.valid_hours, 8760)
  assert_true(wr.calm_count > 0)
  let mut sec_total = 0
  let mut pct_total = wr.calm_pct
  for i in 0..<16 {
    let s = wr.sectors[i]
    sec_total = sec_total + s.count
    pct_total = pct_total + s.frequency_pct
    assert_eq(
      s.bin_light_count +
      s.bin_moderate_count +
      s.bin_fresh_count +
      s.bin_strong_count,
      s.count,
    )
  }
  assert_eq(wr.calm_count + sec_total, wr.valid_hours)
  assert_true((pct_total - 100.0).abs() < 1.0e-11)

  // Verify exact sector boundaries around 0/360 and 11.25 deg
  let base = @epw.parse_epw(sample_rich_epw).unwrap()
  let r0 = base.records[0]
  let custom_doc : @epw.EpwDocument = {
    ..base,
    records: [
      { ..r0, wind_dir_deg: 0.0, wind_speed_ms: 2.0, },
      { ..r0, wind_dir_deg: 360.0, wind_speed_ms: 4.0, },
      { ..r0, wind_dir_deg: 350.0, wind_speed_ms: 7.0, },
      { ..r0, wind_dir_deg: 11.24, wind_speed_ms: 11.0, },
      { ..r0, wind_dir_deg: 11.25, wind_speed_ms: 3.5, },
      { ..r0, wind_dir_deg: 180.0, wind_speed_ms: 0.2, },
    ],
  }
  let cwr = @epw.compute_wind_rose(custom_doc, calm_threshold_ms=0.5).unwrap()
  assert_eq(cwr.calm_count, 1)
  assert_eq(cwr.sectors[0].label, "N")
  assert_eq(cwr.sectors[0].count, 4)
  assert_eq(cwr.sectors[0].bin_light_count, 1)
  assert_eq(cwr.sectors[0].bin_moderate_count, 1)
  assert_eq(cwr.sectors[0].bin_fresh_count, 1)
  assert_eq(cwr.sectors[0].bin_strong_count, 1)
  assert_eq(cwr.sectors[1].label, "NNE")
  assert_eq(cwr.sectors[1].count, 1)
}

///|
test "ASHRAE 55-2020 adaptive thermal comfort bands and 6-zone bioclimatic exact partition" {
  let c = @epw.compute_thermal_comfort(@epw.fixture_temperate_tmy())
  assert_eq(c.valid_hours, 8760)
  assert_true(c.adaptive_90_hours <= c.adaptive_80_hours)
  assert_true(c.adaptive_80_hours <= c.adaptive_applicable_hours)
  assert_true(c.adaptive_applicable_hours <= c.valid_hours)
  let zone_sum = c.comfort_static_hours +
    c.natural_ventilation_hours +
    c.dehumidification_hours +
    c.active_cooling_hours +
    c.passive_solar_heating_hours +
    c.active_heating_hours
  assert_eq(zone_sum, c.valid_hours)

  // Verify July ASHRAE 55 adaptive neutral formula t_comf = 0.31 * t_pma + 17.8
  let jul = c.monthly[6]
  assert_eq(jul.month, 7)
  assert_true(jul.applicable)
  assert_true(
    (jul.neutral_temp_c - (0.31 * jul.prevailing_mean_out_c + 17.8)).abs() <
    1.0e-12,
  )
  assert_true((jul.high_80_c - jul.low_80_c - 7.0).abs() < 1.0e-12)
  assert_true((jul.high_90_c - jul.low_90_c - 5.0).abs() < 1.0e-12)
}

///|
test "climate snapshot diff gate: zero drift on round-trip, warming detection on 2050 scenario" {
  let base = @epw.fixture_temperate_tmy()
  let rt = @epw.parse_epw(@epw.serialize_epw(base)).unwrap()
  let d_same = @epw.diff_epw(
    base,
    rt,
    max_temp_delta_c=1.0e-12,
    max_dd_delta=1.0e-12,
    max_ghi_rel_diff=1.0e-12,
    max_design_delta_c=1.0e-12,
  ).unwrap()
  assert_true(d_same.within_tolerance)
  assert_eq(d_same.max_abs_temp_diff_c, 0.0)

  let fut = @epw.fixture_temperate_future_2050()
  let d_fut = @epw.diff_epw(base, fut, max_temp_delta_c=0.5).unwrap()
  assert_eq(d_fut.within_tolerance, false)
  assert_true((d_fut.mean_temp_delta_c - 2.5).abs() < 0.05)
  assert_true(d_fut.hdd_hourly_delta < -400.0)
  assert_true(d_fut.cdd_hourly_delta > 250.0)
  assert_true(d_fut.annual_ghi_delta_kwh_m2 > 40.0)
}

///|
test "missing-value sentinels are excluded cleanly from summary and degree-day metrics" {
  let base = @epw.parse_epw(sample_rich_epw).unwrap()
  let r0 = base.records[0]
  let doc_missing : @epw.EpwDocument = {
    ..base,
    records: [
      { ..r0, dry_bulb_c: 10.0, ghi_wh_m2: 200.0, },
      { ..r0, hour: 2, dry_bulb_c: 99.9, ghi_wh_m2: 9999.0, },
    ],
  }
  let s = @epw.compute_solar_summary(doc_missing)
  assert_true((s.annual_mean_db_c - 10.0).abs() < 1.0e-12)
  assert_true((s.annual_ghi_kwh_m2 - 0.2).abs() < 1.0e-12)
  let dd = @epw.compute_hdd_cdd(doc_missing, hdd_base_c=18.0, cdd_base_c=18.0)
  assert_true((dd.annual_hdd_hourly - 8.0 / 24.0).abs() < 1.0e-12)
  assert_eq(dd.annual_cdd_hourly, 0.0)
}
