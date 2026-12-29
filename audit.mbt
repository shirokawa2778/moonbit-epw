///|
/// Advance `(month, day, hour)` by one hourly step on a 365- or 366-day calendar.
fn next_epw_hour(
  month : Int32,
  day : Int32,
  hour : Int32,
  is_leap : Bool,
) -> (Int32, Int32, Int32) {
  if hour < 24 {
    return (month, day, hour + 1)
  }
  let dim = days_in_month_flag(month, is_leap)
  if day < dim {
    return (month, day + 1, 1)
  }
  if month < 12 {
    return (month + 1, 1, 1)
  }
  (1, 1, 1)
}

///|
/// Independently audit an `EpwDocument` for chronological continuity, missing-value rates,
/// physical solar radiation closure (`|GHI - (DHI + DNI*cos(theta_z))|`), nighttime zero radiation,
/// thermodynamic psychrometric consistency (`T_dp <= T_db + eps` & Magnus-Tetens RH cross-check),
/// wind bounds, ISA pressure-altitude sanity, and Celsius-vs-Fahrenheit degree-day unit invariance (`< 1e-12`).
pub fn audit_epw(
  doc : EpwDocument,
  config~ : AuditConfig = AuditConfig::default(),
) -> EpwAuditCertificate {
  let n = doc.records.length()
  let is_leap = doc.holidays_dst.leap_year_observed
  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let expected_n = (if is_leap { 8784 } else { 8760 }) * rph
  let full_year = n == expected_n
  let issues : Array[String] = []

  if n == 0 {
    issues.push("Document contains zero weather records")
  }
  if config.require_full_year && !full_year {
    issues.push(
      "Expected full-year coverage of " +
      expected_n.to_string() +
      " records (leap=" +
      is_leap.to_string() +
      ", rph=" +
      rph.to_string() +
      "), found " +
      n.to_string(),
    )
  }

  // Chronological continuity check
  let mut chrono_breaks = 0
  if n > 0 && rph == 1 {
    if config.require_full_year {
      let r0 = doc.records[0]
      if r0.month != 1 || r0.day != 1 || r0.hour != 1 {
        chrono_breaks = chrono_breaks + 1
      }
    }
    for i in 1..<n {
      let prev = doc.records[i - 1]
      let cur = doc.records[i]
      let (em, ed, eh) = next_epw_hour(prev.month, prev.day, prev.hour, is_leap)
      if cur.month != em || cur.day != ed || cur.hour != eh {
        chrono_breaks = chrono_breaks + 1
      }
    }
  } else if n > 1 {
    // Sub-hourly monotonic check
    for i in 1..<n {
      let prev = doc.records[i - 1]
      let cur = doc.records[i]
      let prev_key = day_of_year(prev.month, prev.day, is_leap) * 1440 +
        (prev.hour - 1) * 60 +
        prev.minute
      let cur_key = day_of_year(cur.month, cur.day, is_leap) * 1440 +
        (cur.hour - 1) * 60 +
        cur.minute
      if cur_key <= prev_key {
        chrono_breaks = chrono_breaks + 1
      }
    }
  }
  if chrono_breaks > 0 {
    issues.push(
      "Chronological continuity broken at " +
      chrono_breaks.to_string() +
      " transition(s)",
    )
  }

  // Leap-year header consistency check
  let mut feb29_count = 0
  for i in 0..<n {
    if doc.records[i].month == 2 && doc.records[i].day == 29 {
      feb29_count = feb29_count + 1
    }
  }
  if !is_leap && feb29_count > 0 {
    issues.push(
      "Found " +
      feb29_count.to_string() +
      " Feb 29 records while HOLIDAYS/DAYLIGHT SAVINGS declares LeapYearObserved=No",
    )
  }
  if is_leap && config.require_full_year && feb29_count == 0 {
    issues.push(
      "HOLIDAYS/DAYLIGHT SAVINGS declares LeapYearObserved=Yes but no Feb 29 records found",
    )
  }

  let mut miss_db = 0
  let mut miss_dp = 0
  let mut miss_rh = 0
  let mut miss_p = 0
  let mut miss_ghi = 0
  let mut miss_dni = 0
  let mut miss_dhi = 0
  let mut miss_wd = 0
  let mut miss_ws = 0

  let mut day_solar_hrs = 0
  let mut closure_sq_sum = 0.0
  let mut closure_max = 0.0
  let mut max_kt = 0.0
  let mut kt_viol = 0
  let mut night_rad_viol = 0
  let mut neg_rad_viol = 0

  let mut dp_gt_db = 0
  let mut rh_range_viol = 0
  let mut rh_mag_cnt = 0
  let mut rh_mag_sq_sum = 0.0
  let mut rh_mag_viol = 0

  let mut wind_viol = 0
  let mut press_viol = 0
  let p_isa = isa_standard_pressure_pa(doc.location.elevation_m)

  for i in 0..<n {
    let r = doc.records[i]
    let db_ok = !is_missing_temp(r.dry_bulb_c)
    let dp_ok = !is_missing_temp(r.dew_point_c)
    let rh_ok = !is_missing_rh(r.rel_humidity_pct)
    let p_ok = !is_missing_pressure(r.atmos_pressure_pa)
    let ghi_ok = !is_missing_rad(r.ghi_wh_m2)
    let dni_ok = !is_missing_rad(r.dni_wh_m2)
    let dhi_ok = !is_missing_rad(r.dhi_wh_m2)
    let wd_ok = !is_missing_wind_dir(r.wind_dir_deg)
    let ws_ok = !is_missing_wind_speed(r.wind_speed_ms)

    if !db_ok {
      miss_db = miss_db + 1
    }
    if !dp_ok {
      miss_dp = miss_dp + 1
    }
    if !rh_ok {
      miss_rh = miss_rh + 1
    }
    if !p_ok {
      miss_p = miss_p + 1
    }
    if !ghi_ok {
      miss_ghi = miss_ghi + 1
    }
    if !dni_ok {
      miss_dni = miss_dni + 1
    }
    if !dhi_ok {
      miss_dhi = miss_dhi + 1
    }
    if !wd_ok {
      miss_wd = miss_wd + 1
    }
    if !ws_ok {
      miss_ws = miss_ws + 1
    }

    // Radiation checks against exact Spencer/NOAA solar zenith angle
    if (ghi_ok && r.ghi_wh_m2 < 0.0) ||
      (dni_ok && r.dni_wh_m2 < 0.0) ||
      (dhi_ok && r.dhi_wh_m2 < 0.0) {
      neg_rad_viol = neg_rad_viol + 1
    }
    let sp = solar_position_for_record(doc, r)
    if ghi_ok && sp.cos_zenith > 0.087 && sp.extraterrestrial_hor_w_m2 > 1.0e-9 {
      let kt = compute_clearness_index(r.ghi_wh_m2, sp)
      if kt > max_kt {
        max_kt = kt
      }
      if kt > config.max_clearness_index_kt {
        kt_viol = kt_viol + 1
      }
    }
    // Independent nighttime zero-radiation check per channel (never masked by missing DNI/DHI!)
    if sp.cos_zenith <= -0.05 {
      if (ghi_ok && r.ghi_wh_m2 > config.max_night_rad_wh_m2) ||
        (dni_ok && r.dni_wh_m2 > config.max_night_rad_wh_m2) ||
        (dhi_ok && r.dhi_wh_m2 > config.max_night_rad_wh_m2) {
        night_rad_viol = night_rad_viol + 1
      }
    }
    if ghi_ok && dni_ok && dhi_ok && sp.cos_zenith > 0.087 {
      // Sun > ~5 deg above horizon: check horizontal radiation closure
      let expected_ghi = r.dhi_wh_m2 + r.dni_wh_m2 * sp.cos_zenith
      let err = (r.ghi_wh_m2 - expected_ghi).abs()
      day_solar_hrs = day_solar_hrs + 1
      closure_sq_sum = closure_sq_sum + err * err
      if err > closure_max {
        closure_max = err
      }
    }

    // Psychrometric consistency checks
    if db_ok && dp_ok {
      if r.dew_point_c > r.dry_bulb_c + config.dew_point_tolerance_c {
        dp_gt_db = dp_gt_db + 1
      }
      if rh_ok {
        let rh_calc = rh_from_db_dp(r.dry_bulb_c, r.dew_point_c)
        let diff = (r.rel_humidity_pct - rh_calc).abs()
        rh_mag_cnt = rh_mag_cnt + 1
        rh_mag_sq_sum = rh_mag_sq_sum + diff * diff
        if diff > config.max_rh_discrepancy_pct {
          rh_mag_viol = rh_mag_viol + 1
        }
      }
    }
    if rh_ok && (r.rel_humidity_pct < 0.0 || r.rel_humidity_pct > 100.0) {
      rh_range_viol = rh_range_viol + 1
    }

    // Wind bounds
    if (wd_ok && (r.wind_dir_deg < 0.0 || r.wind_dir_deg > 360.0)) ||
      (ws_ok && r.wind_speed_ms < 0.0) {
      wind_viol = wind_viol + 1
    }

    // Pressure altitude sanity against ISA
    if p_ok {
      let rel_dev = (r.atmos_pressure_pa - p_isa).abs() / p_isa
      if rel_dev > config.max_pressure_rel_dev {
        press_viol = press_viol + 1
      }
    }
  }

  let denom = if n > 0 { n.to_double() } else { 1.0 }
  let miss_counts : FixedArray[Int32] = [
    miss_db, miss_dp, miss_rh, miss_p, miss_ghi, miss_dni, miss_dhi, miss_wd, miss_ws,
  ]
  let mut max_miss_pct = 0.0
  for k in 0..<9 {
    let pct = 100.0 * miss_counts[k].to_double() / denom
    if pct > max_miss_pct {
      max_miss_pct = pct
    }
  }
  if max_miss_pct > config.max_missing_rate_pct {
    issues.push(
      "Missing-value rate " +
      max_miss_pct.to_string() +
      "% exceeds threshold " +
      config.max_missing_rate_pct.to_string() +
      "%",
    )
  }

  let closure_rmse = if day_solar_hrs > 0 {
    (closure_sq_sum / day_solar_hrs.to_double()).sqrt()
  } else {
    0.0
  }
  if day_solar_hrs == 0 {
    issues.push(
      "Zero valid daytime solar hours available to verify radiation closure",
    )
  } else {
    if closure_rmse > config.max_solar_closure_rmse_wh_m2 {
      issues.push(
        "Solar closure RMSE " +
        closure_rmse.to_string() +
        " Wh/m^2 exceeds threshold " +
        config.max_solar_closure_rmse_wh_m2.to_string(),
      )
    }
    if closure_max > config.max_solar_closure_max_err_wh_m2 {
      issues.push(
        "Solar closure max error " +
        closure_max.to_string() +
        " Wh/m^2 exceeds threshold " +
        config.max_solar_closure_max_err_wh_m2.to_string(),
      )
    }
  }

  if kt_viol > 0 {
    issues.push(
      "Daytime clearness index k_t exceeded " +
      config.max_clearness_index_kt.to_string() +
      " on " +
      kt_viol.to_string() +
      " hour(s) (max k_t=" +
      max_kt.to_string() +
      ")",
    )
  }
  if night_rad_viol > 0 {
    issues.push(
      "Nighttime positive radiation violations: " + night_rad_viol.to_string(),
    )
  }
  if neg_rad_viol > 0 {
    issues.push(
      "Negative solar radiation values detected: " + neg_rad_viol.to_string(),
    )
  }
  if dp_gt_db > 0 {
    issues.push(
      "Dew-point exceeded dry-bulb beyond tolerance on " +
      dp_gt_db.to_string() +
      " record(s)",
    )
  }
  if rh_range_viol > 0 {
    issues.push(
      "Relative humidity outside [0, 100]% on " +
      rh_range_viol.to_string() +
      " record(s)",
    )
  }
  let rh_mag_rmse = if rh_mag_cnt > 0 {
    (rh_mag_sq_sum / rh_mag_cnt.to_double()).sqrt()
  } else {
    0.0
  }
  if rh_mag_cnt == 0 {
    issues.push("Zero valid (T_db, T_dp, RH) triples for Magnus-Tetens check")
  }
  if rh_mag_viol > 0 {
    issues.push(
      "Magnus-Tetens RH discrepancy exceeded " +
      config.max_rh_discrepancy_pct.to_string() +
      "% on " +
      rh_mag_viol.to_string() +
      " record(s)",
    )
  }
  if wind_viol > 0 {
    issues.push(
      "Wind direction/speed out-of-range violations: " + wind_viol.to_string(),
    )
  }
  if press_viol > 0 {
    issues.push(
      "Atmospheric pressure deviated from ISA elevation standard on " +
      press_viol.to_string() +
      " record(s)",
    )
  }

  // Independent temperature unit invariance check: Celsius vs Fahrenheit degree-day scaling (< 1e-12)
  let dd_c = compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=Celsius,
  )
  let dd_f = compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=Fahrenheit,
  )
  let hdd_scale = if dd_c.annual_hdd_hourly > 1.0 {
    dd_c.annual_hdd_hourly
  } else {
    1.0
  }
  let cdd_scale = if dd_c.annual_cdd_hourly > 1.0 {
    dd_c.annual_cdd_hourly
  } else {
    1.0
  }
  let err_h = (delta_f_to_c(dd_f.annual_hdd_hourly) - dd_c.annual_hdd_hourly).abs() /
    hdd_scale
  let err_c = (delta_f_to_c(dd_f.annual_cdd_hourly) - dd_c.annual_cdd_hourly).abs() /
    cdd_scale
  let unit_inv_err = if err_h > err_c { err_h } else { err_c }
  if unit_inv_err > 1.0e-12 {
    issues.push(
      "Temperature unit invariance error " +
      unit_inv_err.to_string() +
      " exceeded 1e-12",
    )
  }

  let canonical = serialize_epw(doc)
  let sha256_hex = sha256_string_hex(canonical)
  let certified = issues.length() == 0 && n > 0 && day_solar_hrs > 0

  {
    certified,
    station_label: doc.station_label(),
    record_count: n,
    expected_record_count: expected_n,
    records_per_hour: rph,
    leap_year_observed: is_leap,
    chronological_ok: chrono_breaks == 0,
    chronological_breaks: chrono_breaks,
    full_year_coverage: full_year,
    missing_dry_bulb_count: miss_db,
    missing_dew_point_count: miss_dp,
    missing_rh_count: miss_rh,
    missing_pressure_count: miss_p,
    missing_ghi_count: miss_ghi,
    missing_dni_count: miss_dni,
    missing_dhi_count: miss_dhi,
    missing_wind_dir_count: miss_wd,
    missing_wind_speed_count: miss_ws,
    max_missing_rate_pct: max_miss_pct,
    daytime_solar_hours: day_solar_hrs,
    solar_closure_rmse_wh_m2: closure_rmse,
    solar_closure_max_err_wh_m2: closure_max,
    max_clearness_index_kt: max_kt,
    clearness_index_violations: kt_viol,
    nighttime_rad_violations: night_rad_viol,
    negative_radiation_violations: neg_rad_viol,
    dew_point_exceeds_dry_bulb_count: dp_gt_db,
    rh_out_of_range_count: rh_range_viol,
    rh_magnus_rmse_pct: rh_mag_rmse,
    rh_magnus_violations: rh_mag_viol,
    wind_violations: wind_viol,
    pressure_sanity_violations: press_viol,
    temp_unit_invariance_err: unit_inv_err,
    canonical_sha256_hex: sha256_hex,
    issues,
  }
}
