///|
let compass_labels : FixedArray[String] = [
  "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W",
  "WNW", "NW", "NNW",
]

///|
/// Linear-interpolated empirical quantile matching `numpy.quantile(sorted, q, method="linear")`.
fn linear_quantile_sorted(sorted : Array[Double], q : Double) -> Double {
  let n = sorted.length()
  if n == 0 {
    return 0.0
  }
  if n == 1 {
    return sorted[0]
  }
  let qc = if q < 0.0 { 0.0 } else if q > 1.0 { 1.0 } else { q }
  let pos = qc * (n - 1).to_double()
  let lo = pos.floor().to_int()
  let hi = if lo + 1 < n { lo + 1 } else { n - 1 }
  let frac = pos - lo.to_double()
  sorted[lo] + frac * (sorted[hi] - sorted[lo])
}

///|
/// Compute monthly and annual Heating & Cooling Degree Days (`HDD` / `CDD`) via both hourly integration
/// and daily min-max mean methods. Base temperatures are passed in Celsius (`hdd_base_c`, `cdd_base_c`)
/// and converted identically when `unit=Fahrenheit` (`°F-days = 1.8 * °C-days`).
pub fn compute_hdd_cdd(
  doc : EpwDocument,
  hdd_base_c~ : Double = 18.0,
  cdd_base_c~ : Double = 18.0,
  unit~ : TempUnit = Celsius,
) -> DegreeDaysReport {
  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let dt_day = 1.0 / (24.0 * rph.to_double())
  let h_base = match unit {
    Celsius => hdd_base_c
    Fahrenheit => celsius_to_fahrenheit(hdd_base_c)
  }
  let c_base = match unit {
    Celsius => cdd_base_c
    Fahrenheit => celsius_to_fahrenheit(cdd_base_c)
  }

  let m_valid : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_hdd_hr : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_cdd_hr : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_hdd_day : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_cdd_day : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_days : FixedArray[Int32] = FixedArray::make(12, 0)

  // Daily min/max accumulators indexed by (month 1..12, day 1..31) -> 12 * 31 = 372 slots
  let day_seen : FixedArray[Bool] = FixedArray::make(372, false)
  let day_min : FixedArray[Double] = FixedArray::make(372, 1.0e9)
  let day_max : FixedArray[Double] = FixedArray::make(372, -1.0e9)

  for i in 0..<doc.records.length() {
    let rec = doc.records[i]
    if is_missing_temp(rec.dry_bulb_c) || rec.month < 1 || rec.month > 12 {
      continue
    }
    let m_idx = rec.month - 1
    let t = match unit {
      Celsius => rec.dry_bulb_c
      Fahrenheit => celsius_to_fahrenheit(rec.dry_bulb_c)
    }
    m_valid[m_idx] = m_valid[m_idx] + 1
    if t < h_base {
      m_hdd_hr[m_idx] = m_hdd_hr[m_idx] + (h_base - t) * dt_day
    }
    if t > c_base {
      m_cdd_hr[m_idx] = m_cdd_hr[m_idx] + (t - c_base) * dt_day
    }
    if rec.day >= 1 && rec.day <= 31 {
      let slot = m_idx * 31 + (rec.day - 1)
      if !day_seen[slot] {
        day_seen[slot] = true
        day_min[slot] = t
        day_max[slot] = t
      } else {
        if t < day_min[slot] {
          day_min[slot] = t
        }
        if t > day_max[slot] {
          day_max[slot] = t
        }
      }
    }
  }

  let mut ann_hdd_hr = 0.0
  let mut ann_cdd_hr = 0.0
  let mut ann_hdd_day = 0.0
  let mut ann_cdd_day = 0.0
  let monthly : Array[MonthlyDegreeDays] = Array(capacity=12)

  for m in 0..<12 {
    for d in 0..<31 {
      let slot = m * 31 + d
      if day_seen[slot] {
        m_days[m] = m_days[m] + 1
        let t_mean = 0.5 * (day_min[slot] + day_max[slot])
        if t_mean < h_base {
          m_hdd_day[m] = m_hdd_day[m] + (h_base - t_mean)
        }
        if t_mean > c_base {
          m_cdd_day[m] = m_cdd_day[m] + (t_mean - c_base)
        }
      }
    }
    let hdh_m = m_hdd_hr[m] * 24.0
    let cdh_m = m_cdd_hr[m] * 24.0
    ann_hdd_hr = ann_hdd_hr + m_hdd_hr[m]
    ann_cdd_hr = ann_cdd_hr + m_cdd_hr[m]
    ann_hdd_day = ann_hdd_day + m_hdd_day[m]
    ann_cdd_day = ann_cdd_day + m_cdd_day[m]
    monthly.push({
      month: m + 1,
      days_count: m_days[m],
      valid_hours: m_valid[m],
      hdd_hourly: m_hdd_hr[m],
      cdd_hourly: m_cdd_hr[m],
      hdh: hdh_m,
      cdh: cdh_m,
      hdd_daily_mean: m_hdd_day[m],
      cdd_daily_mean: m_cdd_day[m],
    })
  }

  {
    unit,
    hdd_base: h_base,
    cdd_base: c_base,
    annual_hdd_hourly: ann_hdd_hr,
    annual_cdd_hourly: ann_cdd_hr,
    annual_hdh: ann_hdd_hr * 24.0,
    annual_cdh: ann_cdd_hr * 24.0,
    annual_hdd_daily_mean: ann_hdd_day,
    annual_cdd_daily_mean: ann_cdd_day,
    monthly,
  }
}

///|
/// Compute ASHRAE enthalpy-based sensible and latent outdoor-air cooling load hours and energy indices
/// (`kJ·h/kg_dry_air`) relative to configurable indoor reference thresholds (`sensible_base_c=24.0 °C`,
/// `latent_w_base_kg_kg=0.0093 kg/kg`, `enthalpy_base_kj_kg=48.0 kJ/kg`).
pub fn compute_enthalpy_load_hours(
  doc : EpwDocument,
  sensible_base_c~ : Double = 24.0,
  latent_w_base_kg_kg~ : Double = 0.0093,
  enthalpy_base_kj_kg~ : Double = 48.0,
) -> EnthalpyLoadReport {
  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let dt_hr = 1.0 / rph.to_double()
  let p_isa = isa_standard_pressure_pa(doc.location.elevation_m)

  let m_valid : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_enth_hrs : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_sens_hrs : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_lat_hrs : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_sim_hrs : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_sens_only : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_lat_only : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_econ_hrs : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_enth_idx : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_sens_idx : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_lat_idx : FixedArray[Double] = FixedArray::make(12, 0.0)

  let mut sum_h = 0.0
  let mut cnt_h = 0
  let mut max_h = -1.0e9

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if is_missing_temp(r.dry_bulb_c) || r.month < 1 || r.month > 12 {
      continue
    }
    let db = r.dry_bulb_c
    let dp = if !is_missing_temp(r.dew_point_c) {
      if r.dew_point_c > db {
        db
      } else {
        r.dew_point_c
      }
    } else if !is_missing_rh(r.rel_humidity_pct) {
      dew_point_from_db_rh(db, r.rel_humidity_pct)
    } else {
      db - 5.0
    }
    let p = if is_missing_pressure(r.atmos_pressure_pa) {
      p_isa
    } else {
      r.atmos_pressure_pa
    }
    let w = humidity_ratio(sat_vapor_pressure_pa(dp), p)
    let h = moist_air_enthalpy_kj_kg(db, w)
    let m = r.month - 1

    m_valid[m] = m_valid[m] + dt_hr
    sum_h = sum_h + h
    cnt_h = cnt_h + 1
    if h > max_h {
      max_h = h
    }

    let is_sens = db > sensible_base_c
    let is_lat = w > latent_w_base_kg_kg
    if h > enthalpy_base_kj_kg {
      m_enth_hrs[m] = m_enth_hrs[m] + dt_hr
      m_enth_idx[m] = m_enth_idx[m] + (h - enthalpy_base_kj_kg) * dt_hr
    }
    if is_sens {
      m_sens_hrs[m] = m_sens_hrs[m] + dt_hr
      m_sens_idx[m] = m_sens_idx[m] + 1.006 * (db - sensible_base_c) * dt_hr
    }
    if is_lat {
      m_lat_hrs[m] = m_lat_hrs[m] + dt_hr
      m_lat_idx[m] = m_lat_idx[m] + 2501.0 * (w - latent_w_base_kg_kg) * dt_hr
    }
    if is_sens && is_lat {
      m_sim_hrs[m] = m_sim_hrs[m] + dt_hr
    } else if is_sens {
      m_sens_only[m] = m_sens_only[m] + dt_hr
    } else if is_lat {
      m_lat_only[m] = m_lat_only[m] + dt_hr
    }
    if !is_sens && h <= enthalpy_base_kj_kg {
      m_econ_hrs[m] = m_econ_hrs[m] + dt_hr
    }
  }

  let mut ann_valid = 0.0
  let mut ann_enth_hrs = 0.0
  let mut ann_sens_hrs = 0.0
  let mut ann_lat_hrs = 0.0
  let mut ann_sim_hrs = 0.0
  let mut ann_sens_only = 0.0
  let mut ann_lat_only = 0.0
  let mut ann_econ = 0.0
  let mut ann_enth_idx = 0.0
  let mut ann_sens_idx = 0.0
  let mut ann_lat_idx = 0.0
  let monthly : Array[MonthlyEnthalpyLoad] = Array(capacity=12)

  for m in 0..<12 {
    ann_valid = ann_valid + m_valid[m]
    ann_enth_hrs = ann_enth_hrs + m_enth_hrs[m]
    ann_sens_hrs = ann_sens_hrs + m_sens_hrs[m]
    ann_lat_hrs = ann_lat_hrs + m_lat_hrs[m]
    ann_sim_hrs = ann_sim_hrs + m_sim_hrs[m]
    ann_sens_only = ann_sens_only + m_sens_only[m]
    ann_lat_only = ann_lat_only + m_lat_only[m]
    ann_econ = ann_econ + m_econ_hrs[m]
    ann_enth_idx = ann_enth_idx + m_enth_idx[m]
    ann_sens_idx = ann_sens_idx + m_sens_idx[m]
    ann_lat_idx = ann_lat_idx + m_lat_idx[m]
    monthly.push({
      month: m + 1,
      valid_hours: m_valid[m],
      enthalpy_cooling_hours: m_enth_hrs[m],
      sensible_cooling_hours: m_sens_hrs[m],
      latent_cooling_hours: m_lat_hrs[m],
      simultaneous_sensible_latent_hours: m_sim_hrs[m],
      sensible_only_hours: m_sens_only[m],
      latent_only_hours: m_lat_only[m],
      economizer_hours: m_econ_hrs[m],
      cooling_enthalpy_kj_hr_kg: m_enth_idx[m],
      sensible_cooling_kj_hr_kg: m_sens_idx[m],
      latent_cooling_kj_hr_kg: m_lat_idx[m],
    })
  }

  {
    sensible_base_c,
    latent_w_base_kg_kg,
    enthalpy_base_kj_kg,
    valid_hours: ann_valid,
    enthalpy_cooling_hours: ann_enth_hrs,
    sensible_cooling_hours: ann_sens_hrs,
    latent_cooling_hours: ann_lat_hrs,
    simultaneous_sensible_latent_hours: ann_sim_hrs,
    sensible_only_hours: ann_sens_only,
    latent_only_hours: ann_lat_only,
    economizer_hours: ann_econ,
    cooling_enthalpy_kj_hr_kg: ann_enth_idx,
    sensible_cooling_kj_hr_kg: ann_sens_idx,
    latent_cooling_kj_hr_kg: ann_lat_idx,
    mean_annual_enthalpy_kj_kg: if cnt_h > 0 {
      sum_h / cnt_h.to_double()
    } else {
      0.0
    },
    max_annual_enthalpy_kj_kg: if cnt_h > 0 {
      max_h
    } else {
      0.0
    },
    monthly,
  }
}

///|
/// Compute ASHRAE climatic design conditions: `0.4%`, `1.0%`, `2.0%` cooling dry-bulb + mean coincident
/// wet-bulb (`MCWB`) & enthalpy, `99.0%` & `99.6%` heating dry-bulb, annual extremes, and mean diurnal range.
pub fn compute_design_days(
  doc : EpwDocument,
) -> Result[DesignDaysReport, EpwError] {
  let dbs : Array[Double] = Array(capacity=doc.records.length())
  let wbs : Array[Double] = Array(capacity=doc.records.length())
  let enths : Array[Double] = Array(capacity=doc.records.length())

  let day_seen : FixedArray[Bool] = FixedArray::make(372, false)
  let day_min : FixedArray[Double] = FixedArray::make(372, 1.0e9)
  let day_max : FixedArray[Double] = FixedArray::make(372, -1.0e9)

  let p_isa = isa_standard_pressure_pa(doc.location.elevation_m)
  let mut sum_db = 0.0
  let mut sum_wb = 0.0
  let mut max_dp = -1.0e9
  let mut has_dp = false

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if is_missing_temp(r.dry_bulb_c) {
      continue
    }
    let db = r.dry_bulb_c
    let dp = if !is_missing_temp(r.dew_point_c) {
      if r.dew_point_c > max_dp {
        max_dp = r.dew_point_c
        has_dp = true
      }
      r.dew_point_c
    } else if !is_missing_rh(r.rel_humidity_pct) {
      let derived = dew_point_from_db_rh(db, r.rel_humidity_pct)
      if derived > max_dp {
        max_dp = derived
        has_dp = true
      }
      derived
    } else {
      db - 5.0
    }
    let p = if is_missing_pressure(r.atmos_pressure_pa) {
      p_isa
    } else {
      r.atmos_pressure_pa
    }
    let ps = compute_psychro_state(db, dp, p)
    dbs.push(db)
    wbs.push(ps.wet_bulb_c)
    enths.push(ps.enthalpy_kj_kg)
    sum_db = sum_db + db
    sum_wb = sum_wb + ps.wet_bulb_c

    if r.month >= 1 && r.month <= 12 && r.day >= 1 && r.day <= 31 {
      let slot = (r.month - 1) * 31 + (r.day - 1)
      if !day_seen[slot] {
        day_seen[slot] = true
        day_min[slot] = db
        day_max[slot] = db
      } else {
        if db < day_min[slot] {
          day_min[slot] = db
        }
        if db > day_max[slot] {
          day_max[slot] = db
        }
      }
    }
  }

  let n = dbs.length()
  if n == 0 {
    return Err(
      InvalidParameter(
        "Cannot compute ASHRAE design days: zero valid dry-bulb records",
      ),
    )
  }

  let sorted_db : Array[Double] = Array(capacity=n)
  for i in 0..<n {
    sorted_db.push(dbs[i])
  }
  sorted_db.sort()

  let c04 = linear_quantile_sorted(sorted_db, 0.996)
  let c10 = linear_quantile_sorted(sorted_db, 0.990)
  let c20 = linear_quantile_sorted(sorted_db, 0.980)
  let h990 = linear_quantile_sorted(sorted_db, 0.010)
  let h996 = linear_quantile_sorted(sorted_db, 0.004)
  let ext_min = sorted_db[0]
  let ext_max = sorted_db[n - 1]

  let mut wb04_sum = 0.0
  let mut h04_sum = 0.0
  let mut cnt04 = 0
  let mut wb10_sum = 0.0
  let mut h10_sum = 0.0
  let mut cnt10 = 0
  let mut wb20_sum = 0.0
  let mut cnt20 = 0

  for i in 0..<n {
    let db = dbs[i]
    if db >= c04 {
      wb04_sum = wb04_sum + wbs[i]
      h04_sum = h04_sum + enths[i]
      cnt04 = cnt04 + 1
    }
    if db >= c10 {
      wb10_sum = wb10_sum + wbs[i]
      h10_sum = h10_sum + enths[i]
      cnt10 = cnt10 + 1
    }
    if db >= c20 {
      wb20_sum = wb20_sum + wbs[i]
      cnt20 = cnt20 + 1
    }
  }

  let mcwb04 = if cnt04 > 0 { wb04_sum / cnt04.to_double() } else { c04 }
  let enth04 = if cnt04 > 0 { h04_sum / cnt04.to_double() } else { 0.0 }
  let mcwb10 = if cnt10 > 0 { wb10_sum / cnt10.to_double() } else { c10 }
  let enth10 = if cnt10 > 0 { h10_sum / cnt10.to_double() } else { 0.0 }
  let mcwb20 = if cnt20 > 0 { wb20_sum / cnt20.to_double() } else { c20 }

  let mut range_sum = 0.0
  let mut day_cnt = 0
  for slot in 0..<372 {
    if day_seen[slot] {
      range_sum = range_sum + (day_max[slot] - day_min[slot])
      day_cnt = day_cnt + 1
    }
  }
  let diurnal = if day_cnt > 0 { range_sum / day_cnt.to_double() } else { 0.0 }

  Ok({
    valid_hours: n,
    cooling_04_db_c: c04,
    cooling_04_mcwb_c: mcwb04,
    cooling_04_enthalpy_kj_kg: enth04,
    cooling_10_db_c: c10,
    cooling_10_mcwb_c: mcwb10,
    cooling_10_enthalpy_kj_kg: enth10,
    cooling_20_db_c: c20,
    cooling_20_mcwb_c: mcwb20,
    heating_990_db_c: h990,
    heating_996_db_c: h996,
    extreme_max_db_c: ext_max,
    extreme_min_db_c: ext_min,
    annual_mean_db_c: sum_db / n.to_double(),
    annual_mean_wb_c: sum_wb / n.to_double(),
    annual_max_dp_c: if has_dp {
      max_dp
    } else {
      0.0
    },
    mean_diurnal_range_c: diurnal,
  })
}

///|
/// Compute monthly and annual solar irradiation (`kWh/m²` for GHI, DNI, DHI), peak sun hours,
/// and core monthly temperature/humidity/wind climate statistics.
pub fn compute_solar_summary(doc : EpwDocument) -> ClimateSummary {
  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let kwh_scale = 1.0 / (1000.0 * rph.to_double())

  let m_rec : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_db_cnt : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_db_sum : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_db_min : FixedArray[Double] = FixedArray::make(12, 1.0e9)
  let m_db_max : FixedArray[Double] = FixedArray::make(12, -1.0e9)
  let m_rh_cnt : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_rh_sum : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_ws_cnt : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_ws_sum : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_ghi : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_dni : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_dhi : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_max_ghi : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_max_dni : FixedArray[Double] = FixedArray::make(12, 0.0)

  let mut ann_db_cnt = 0
  let mut ann_db_sum = 0.0
  let mut ann_db_min = 1.0e9
  let mut ann_db_max = -1.0e9
  let mut ann_rh_cnt = 0
  let mut ann_rh_sum = 0.0
  let mut ann_ws_cnt = 0
  let mut ann_ws_sum = 0.0
  let mut ann_ghi = 0.0
  let mut ann_dni = 0.0
  let mut ann_dhi = 0.0
  let mut ann_max_ghi = 0.0
  let mut ann_max_dni = 0.0

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if r.month < 1 || r.month > 12 {
      continue
    }
    let m = r.month - 1
    m_rec[m] = m_rec[m] + 1
    if !is_missing_temp(r.dry_bulb_c) {
      m_db_cnt[m] = m_db_cnt[m] + 1
      m_db_sum[m] = m_db_sum[m] + r.dry_bulb_c
      if r.dry_bulb_c < m_db_min[m] {
        m_db_min[m] = r.dry_bulb_c
      }
      if r.dry_bulb_c > m_db_max[m] {
        m_db_max[m] = r.dry_bulb_c
      }
      ann_db_cnt = ann_db_cnt + 1
      ann_db_sum = ann_db_sum + r.dry_bulb_c
      if r.dry_bulb_c < ann_db_min {
        ann_db_min = r.dry_bulb_c
      }
      if r.dry_bulb_c > ann_db_max {
        ann_db_max = r.dry_bulb_c
      }
    }
    if !is_missing_rh(r.rel_humidity_pct) {
      m_rh_cnt[m] = m_rh_cnt[m] + 1
      m_rh_sum[m] = m_rh_sum[m] + r.rel_humidity_pct
      ann_rh_cnt = ann_rh_cnt + 1
      ann_rh_sum = ann_rh_sum + r.rel_humidity_pct
    }
    if !is_missing_wind_speed(r.wind_speed_ms) {
      m_ws_cnt[m] = m_ws_cnt[m] + 1
      m_ws_sum[m] = m_ws_sum[m] + r.wind_speed_ms
      ann_ws_cnt = ann_ws_cnt + 1
      ann_ws_sum = ann_ws_sum + r.wind_speed_ms
    }
    if !is_missing_rad(r.ghi_wh_m2) && r.ghi_wh_m2 >= 0.0 {
      let g = r.ghi_wh_m2 * kwh_scale
      m_ghi[m] = m_ghi[m] + g
      ann_ghi = ann_ghi + g
      if r.ghi_wh_m2 > m_max_ghi[m] {
        m_max_ghi[m] = r.ghi_wh_m2
      }
      if r.ghi_wh_m2 > ann_max_ghi {
        ann_max_ghi = r.ghi_wh_m2
      }
    }
    if !is_missing_rad(r.dni_wh_m2) && r.dni_wh_m2 >= 0.0 {
      let dn = r.dni_wh_m2 * kwh_scale
      m_dni[m] = m_dni[m] + dn
      ann_dni = ann_dni + dn
      if r.dni_wh_m2 > m_max_dni[m] {
        m_max_dni[m] = r.dni_wh_m2
      }
      if r.dni_wh_m2 > ann_max_dni {
        ann_max_dni = r.dni_wh_m2
      }
    }
    if !is_missing_rad(r.dhi_wh_m2) && r.dhi_wh_m2 >= 0.0 {
      let dh = r.dhi_wh_m2 * kwh_scale
      m_dhi[m] = m_dhi[m] + dh
      ann_dhi = ann_dhi + dh
    }
  }

  let monthly : Array[MonthlyClimateSummary] = Array(capacity=12)
  for m in 0..<12 {
    monthly.push({
      month: m + 1,
      record_count: m_rec[m],
      mean_db_c: if m_db_cnt[m] > 0 {
        m_db_sum[m] / m_db_cnt[m].to_double()
      } else {
        0.0
      },
      min_db_c: if m_db_cnt[m] > 0 {
        m_db_min[m]
      } else {
        0.0
      },
      max_db_c: if m_db_cnt[m] > 0 {
        m_db_max[m]
      } else {
        0.0
      },
      mean_rh_pct: if m_rh_cnt[m] > 0 {
        m_rh_sum[m] / m_rh_cnt[m].to_double()
      } else {
        0.0
      },
      mean_wind_ms: if m_ws_cnt[m] > 0 {
        m_ws_sum[m] / m_ws_cnt[m].to_double()
      } else {
        0.0
      },
      ghi_kwh_m2: m_ghi[m],
      dni_kwh_m2: m_dni[m],
      dhi_kwh_m2: m_dhi[m],
      max_ghi_wh_m2: m_max_ghi[m],
      max_dni_wh_m2: m_max_dni[m],
    })
  }

  let days_equiv = if doc.records.length() > 0 {
    doc.records.length().to_double() / (24.0 * rph.to_double())
  } else {
    365.0
  }

  {
    station_label: doc.station_label(),
    record_count: doc.records.length(),
    annual_mean_db_c: if ann_db_cnt > 0 {
      ann_db_sum / ann_db_cnt.to_double()
    } else {
      0.0
    },
    annual_min_db_c: if ann_db_cnt > 0 {
      ann_db_min
    } else {
      0.0
    },
    annual_max_db_c: if ann_db_cnt > 0 {
      ann_db_max
    } else {
      0.0
    },
    annual_mean_rh_pct: if ann_rh_cnt > 0 {
      ann_rh_sum / ann_rh_cnt.to_double()
    } else {
      0.0
    },
    annual_mean_wind_ms: if ann_ws_cnt > 0 {
      ann_ws_sum / ann_ws_cnt.to_double()
    } else {
      0.0
    },
    annual_ghi_kwh_m2: ann_ghi,
    annual_dni_kwh_m2: ann_dni,
    annual_dhi_kwh_m2: ann_dhi,
    daily_peak_sun_hours: if days_equiv > 0.0 {
      ann_ghi / days_equiv
    } else {
      0.0
    },
    max_ghi_wh_m2: ann_max_ghi,
    max_dni_wh_m2: ann_max_dni,
    monthly,
  }
}

///|
/// Compute a 16-sector compass Wind Rose (`N, NNE, ..., NNW`) with calm fraction and 4 speed bins.
pub fn compute_wind_rose(
  doc : EpwDocument,
  calm_threshold_ms~ : Double = 0.5,
) -> Result[WindRoseReport, EpwError] {
  if calm_threshold_ms < 0.0 ||
    calm_threshold_ms.is_nan() ||
    calm_threshold_ms.is_inf() {
    return Err(
      InvalidParameter("calm_threshold_ms must be a finite non-negative number"),
    )
  }
  let counts : FixedArray[Int32] = FixedArray::make(16, 0)
  let sum_spd : FixedArray[Double] = FixedArray::make(16, 0.0)
  let max_spd : FixedArray[Double] = FixedArray::make(16, 0.0)
  let bin1 : FixedArray[Int32] = FixedArray::make(16, 0)
  let bin2 : FixedArray[Int32] = FixedArray::make(16, 0)
  let bin3 : FixedArray[Int32] = FixedArray::make(16, 0)
  let bin4 : FixedArray[Int32] = FixedArray::make(16, 0)

  let mut valid = 0
  let mut calm = 0
  let mut total_spd = 0.0
  let mut overall_max = 0.0

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if is_missing_wind_speed(r.wind_speed_ms) ||
      is_missing_wind_dir(r.wind_dir_deg) {
      continue
    }
    if r.wind_speed_ms < 0.0 || r.wind_dir_deg < 0.0 || r.wind_dir_deg > 360.0 {
      continue
    }
    valid = valid + 1
    let ws = r.wind_speed_ms
    total_spd = total_spd + ws
    if ws > overall_max {
      overall_max = ws
    }
    if ws < calm_threshold_ms || ws == 0.0 {
      calm = calm + 1
      continue
    }
    let mut norm_dir = r.wind_dir_deg
    if norm_dir >= 360.0 {
      norm_dir = norm_dir - 360.0
    }
    let idx = ((norm_dir + 11.25) / 22.5).floor().to_int() % 16
    counts[idx] = counts[idx] + 1
    sum_spd[idx] = sum_spd[idx] + ws
    if ws > max_spd[idx] {
      max_spd[idx] = ws
    }
    if ws < 3.0 {
      bin1[idx] = bin1[idx] + 1
    } else if ws < 6.0 {
      bin2[idx] = bin2[idx] + 1
    } else if ws < 10.0 {
      bin3[idx] = bin3[idx] + 1
    } else {
      bin4[idx] = bin4[idx] + 1
    }
  }

  let sectors : Array[WindRoseSector] = Array(capacity=16)
  let mut best_idx = 0
  let mut best_cnt = -1
  let denom = if valid > 0 { valid.to_double() } else { 1.0 }
  for s in 0..<16 {
    if counts[s] > best_cnt {
      best_cnt = counts[s]
      best_idx = s
    }
    sectors.push({
      label: compass_labels[s],
      center_deg: s.to_double() * 22.5,
      count: counts[s],
      frequency_pct: 100.0 * counts[s].to_double() / denom,
      mean_speed_ms: if counts[s] > 0 {
        sum_spd[s] / counts[s].to_double()
      } else {
        0.0
      },
      max_speed_ms: max_spd[s],
      bin_light_count: bin1[s],
      bin_moderate_count: bin2[s],
      bin_fresh_count: bin3[s],
      bin_strong_count: bin4[s],
    })
  }

  Ok({
    calm_threshold_ms,
    valid_hours: valid,
    calm_count: calm,
    calm_pct: if valid > 0 {
      100.0 * calm.to_double() / denom
    } else {
      0.0
    },
    overall_mean_speed_ms: if valid > 0 {
      total_spd / denom
    } else {
      0.0
    },
    overall_max_speed_ms: overall_max,
    prevailing_sector: if best_cnt > 0 {
      compass_labels[best_idx]
    } else {
      "CALM"
    },
    sectors,
  })
}

///|
/// Compute ANSI/ASHRAE Standard 55-2020 adaptive thermal comfort hours (`80%` & `90%` acceptability bands:
/// `t_comf = 0.31 * t_pma(out) + 17.8 °C`, applicable when `10.0 °C <= t_pma(out) <= 33.5 °C`)
/// plus a mutually-exclusive 6-zone building bioclimatic hours partition summing strictly to `valid_hours`.
pub fn compute_thermal_comfort(doc : EpwDocument) -> ThermalComfortReport {
  let m_sum : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_cnt : FixedArray[Int32] = FixedArray::make(12, 0)

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if is_missing_temp(r.dry_bulb_c) || r.month < 1 || r.month > 12 {
      continue
    }
    let m = r.month - 1
    m_sum[m] = m_sum[m] + r.dry_bulb_c
    m_cnt[m] = m_cnt[m] + 1
  }

  let m_pma : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_app : FixedArray[Bool] = FixedArray::make(12, false)
  let m_neut : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_lo80 : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_hi80 : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_lo90 : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_hi90 : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_in80 : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_in90 : FixedArray[Int32] = FixedArray::make(12, 0)

  for m in 0..<12 {
    if m_cnt[m] > 0 {
      let pma = m_sum[m] / m_cnt[m].to_double()
      m_pma[m] = pma
      let app = pma >= 10.0 && pma <= 33.5
      m_app[m] = app
      let clamped_pma = if pma < 10.0 {
        10.0
      } else if pma > 33.5 {
        33.5
      } else {
        pma
      }
      let neut = 0.31 * clamped_pma + 17.8
      m_neut[m] = neut
      m_lo80[m] = neut - 3.5
      m_hi80[m] = neut + 3.5
      m_lo90[m] = neut - 2.5
      m_hi90[m] = neut + 2.5
    }
  }

  let mut valid_hours = 0
  let mut app_hours = 0
  let mut in80_total = 0
  let mut in90_total = 0

  let mut z_static = 0
  let mut z_nat_vent = 0
  let mut z_dehum = 0
  let mut z_cool = 0
  let mut z_passive_solar = 0
  let mut z_heat = 0

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if is_missing_temp(r.dry_bulb_c) || r.month < 1 || r.month > 12 {
      continue
    }
    valid_hours = valid_hours + 1
    let m = r.month - 1
    let db = r.dry_bulb_c
    if m_app[m] {
      app_hours = app_hours + 1
      if db >= m_lo80[m] && db <= m_hi80[m] {
        m_in80[m] = m_in80[m] + 1
        in80_total = in80_total + 1
      }
      if db >= m_lo90[m] && db <= m_hi90[m] {
        m_in90[m] = m_in90[m] + 1
        in90_total = in90_total + 1
      }
    }

    let rh = if !is_missing_rh(r.rel_humidity_pct) {
      r.rel_humidity_pct
    } else if !is_missing_temp(r.dew_point_c) {
      rh_from_db_dp(db, r.dew_point_c)
    } else {
      50.0
    }
    let dp = if !is_missing_temp(r.dew_point_c) {
      r.dew_point_c
    } else {
      dew_point_from_db_rh(db, rh)
    }
    let ghi = if !is_missing_rad(r.ghi_wh_m2) { r.ghi_wh_m2 } else { 0.0 }

    // Mutually-exclusive & collectively-exhaustive 6-zone bioclimatic partition
    if db < 20.0 {
      if db >= 10.0 && ghi >= 150.0 {
        z_passive_solar = z_passive_solar + 1
      } else {
        z_heat = z_heat + 1
      }
    } else if db <= 29.0 {
      if db <= 26.0 && rh >= 20.0 && rh <= 70.0 {
        z_static = z_static + 1
      } else if dp <= 18.0 {
        z_nat_vent = z_nat_vent + 1
      } else {
        z_dehum = z_dehum + 1
      }
    } else {
      z_cool = z_cool + 1
    }
  }

  let monthly : Array[MonthlyAdaptiveComfort] = Array(capacity=12)
  for m in 0..<12 {
    monthly.push({
      month: m + 1,
      prevailing_mean_out_c: m_pma[m],
      applicable: m_app[m],
      neutral_temp_c: m_neut[m],
      low_80_c: m_lo80[m],
      high_80_c: m_hi80[m],
      low_90_c: m_lo90[m],
      high_90_c: m_hi90[m],
      hours_in_80: m_in80[m],
      hours_in_90: m_in90[m],
      valid_hours: m_cnt[m],
    })
  }

  let denom = if valid_hours > 0 { valid_hours.to_double() } else { 1.0 }
  {
    valid_hours,
    adaptive_applicable_hours: app_hours,
    adaptive_80_hours: in80_total,
    adaptive_80_pct: if valid_hours > 0 {
      100.0 * in80_total.to_double() / denom
    } else {
      0.0
    },
    adaptive_90_hours: in90_total,
    adaptive_90_pct: if valid_hours > 0 {
      100.0 * in90_total.to_double() / denom
    } else {
      0.0
    },
    comfort_static_hours: z_static,
    natural_ventilation_hours: z_nat_vent,
    dehumidification_hours: z_dehum,
    active_cooling_hours: z_cool,
    passive_solar_heating_hours: z_passive_solar,
    active_heating_hours: z_heat,
    monthly,
  }
}

///|
/// Climate snapshot `diff` gate comparing baseline `doc_a` against target `doc_b`
/// (e.g. TMY vs AMY, baseline vs future 2050 warming scenario, or lossless round-trip parity).
pub fn diff_epw(
  doc_a : EpwDocument,
  doc_b : EpwDocument,
  hdd_base_c~ : Double = 18.0,
  cdd_base_c~ : Double = 18.0,
  max_temp_delta_c~ : Double = 0.5,
  max_dd_delta~ : Double = 50.0,
  max_ghi_rel_diff~ : Double = 0.02,
  max_design_delta_c~ : Double = 1.0,
) -> Result[EpwDiffReport, EpwError] {
  let sum_a = compute_solar_summary(doc_a)
  let sum_b = compute_solar_summary(doc_b)
  let dd_a = compute_hdd_cdd(doc_a, hdd_base_c~, cdd_base_c~)
  let dd_b = compute_hdd_cdd(doc_b, hdd_base_c~, cdd_base_c~)
  let des_a = match compute_design_days(doc_a) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let des_b = match compute_design_days(doc_b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let comf_a = compute_thermal_comfort(doc_a)
  let comf_b = compute_thermal_comfort(doc_b)

  let mean_temp_delta = sum_b.annual_mean_db_c - sum_a.annual_mean_db_c
  let max_abs_temp = if doc_a.records.length() == doc_b.records.length() {
    let mut mx = 0.0
    for i in 0..<doc_a.records.length() {
      let ta = doc_a.records[i].dry_bulb_c
      let tb = doc_b.records[i].dry_bulb_c
      if !is_missing_temp(ta) && !is_missing_temp(tb) {
        let d = (tb - ta).abs()
        if d > mx {
          mx = d
        }
      }
    }
    mx
  } else {
    mean_temp_delta.abs()
  }

  let hdd_delta = dd_b.annual_hdd_hourly - dd_a.annual_hdd_hourly
  let cdd_delta = dd_b.annual_cdd_hourly - dd_a.annual_cdd_hourly
  let ghi_delta = sum_b.annual_ghi_kwh_m2 - sum_a.annual_ghi_kwh_m2
  let ghi_denom = if sum_a.annual_ghi_kwh_m2 > 1.0 {
    sum_a.annual_ghi_kwh_m2
  } else {
    1.0
  }
  let ghi_rel = ghi_delta.abs() / ghi_denom
  let cool04_delta = des_b.cooling_04_db_c - des_a.cooling_04_db_c
  let heat996_delta = des_b.heating_996_db_c - des_a.heating_996_db_c
  let comf80_delta = comf_b.adaptive_80_hours - comf_a.adaptive_80_hours

  let violations : Array[String] = []
  if mean_temp_delta.abs() > max_temp_delta_c {
    violations.push(
      "mean_temp_delta_c=" +
      mean_temp_delta.to_string() +
      " exceeds max_temp_delta_c=" +
      max_temp_delta_c.to_string(),
    )
  }
  if hdd_delta.abs() > max_dd_delta {
    violations.push(
      "hdd_hourly_delta=" +
      hdd_delta.to_string() +
      " exceeds max_dd_delta=" +
      max_dd_delta.to_string(),
    )
  }
  if cdd_delta.abs() > max_dd_delta {
    violations.push(
      "cdd_hourly_delta=" +
      cdd_delta.to_string() +
      " exceeds max_dd_delta=" +
      max_dd_delta.to_string(),
    )
  }
  if ghi_rel > max_ghi_rel_diff {
    violations.push(
      "annual_ghi_rel_diff=" +
      ghi_rel.to_string() +
      " exceeds max_ghi_rel_diff=" +
      max_ghi_rel_diff.to_string(),
    )
  }
  if cool04_delta.abs() > max_design_delta_c {
    violations.push(
      "cooling_04_delta_c=" +
      cool04_delta.to_string() +
      " exceeds max_design_delta_c=" +
      max_design_delta_c.to_string(),
    )
  }
  if heat996_delta.abs() > max_design_delta_c {
    violations.push(
      "heating_996_delta_c=" +
      heat996_delta.to_string() +
      " exceeds max_design_delta_c=" +
      max_design_delta_c.to_string(),
    )
  }

  Ok({
    station_a: doc_a.station_label(),
    station_b: doc_b.station_label(),
    record_count_a: doc_a.records.length(),
    record_count_b: doc_b.records.length(),
    mean_temp_delta_c: mean_temp_delta,
    max_abs_temp_diff_c: max_abs_temp,
    hdd_hourly_delta: hdd_delta,
    cdd_hourly_delta: cdd_delta,
    annual_ghi_delta_kwh_m2: ghi_delta,
    annual_ghi_rel_diff: ghi_rel,
    cooling_04_delta_c: cool04_delta,
    heating_996_delta_c: heat996_delta,
    comfort_80_hours_delta: comf80_delta,
    within_tolerance: violations.length() == 0,
    violations,
  })
}

///|
/// Compute monthly and annual tilted Plane-of-Array (POA) solar irradiation (`kWh/m²`) for a PV
/// array or building facade (`tilt_deg` in `0..180°`, `surface_azimuth_deg` in `0..360°`, `0=N, 180=S`).
/// Uses valid per-hour EPW albedo when `use_record_albedo=true`, falling back to `default_albedo`.
pub fn compute_tilted_solar_summary(
  doc : EpwDocument,
  tilt_deg~ : Double = 30.0,
  surface_azimuth_deg~ : Double = 180.0,
  default_albedo~ : Double = 0.2,
  use_record_albedo~ : Bool = true,
  model~ : PoaModel = HayDavies,
) -> Result[TiltedSolarReport, EpwError] {
  if tilt_deg.is_nan() ||
    tilt_deg.is_inf() ||
    tilt_deg < 0.0 ||
    tilt_deg > 180.0 {
    return Err(InvalidParameter("tilt_deg must be a finite angle in [0, 180]"))
  }
  if surface_azimuth_deg.is_nan() ||
    surface_azimuth_deg.is_inf() ||
    surface_azimuth_deg < 0.0 ||
    surface_azimuth_deg > 360.0 {
    return Err(
      InvalidParameter("surface_azimuth_deg must be a finite angle in [0, 360]"),
    )
  }
  if default_albedo.is_nan() ||
    default_albedo.is_inf() ||
    default_albedo < 0.0 ||
    default_albedo > 1.0 {
    return Err(InvalidParameter("default_albedo must be finite in [0, 1]"))
  }

  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let kwh_scale = 1.0 / (1000.0 * rph.to_double())

  let m_rec : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_ghi : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_tot : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_beam : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_diff : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_gnd : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_max : FixedArray[Double] = FixedArray::make(12, 0.0)

  let mut ann_ghi = 0.0
  let mut ann_tot = 0.0
  let mut ann_beam = 0.0
  let mut ann_diff = 0.0
  let mut ann_gnd = 0.0
  let mut ann_max = 0.0

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if r.month < 1 || r.month > 12 {
      continue
    }
    let m = r.month - 1
    m_rec[m] = m_rec[m] + 1
    let sp = solar_position_for_record(doc, r)
    let alb = if use_record_albedo &&
      !is_missing_albedo(r.albedo) &&
      r.albedo >= 0.0 &&
      r.albedo <= 1.0 {
      r.albedo
    } else {
      default_albedo
    }
    let poa = compute_poa_irradiance(
      sp,
      r.ghi_wh_m2,
      r.dni_wh_m2,
      r.dhi_wh_m2,
      tilt_deg,
      surface_azimuth_deg,
      albedo=alb,
      model~,
    )
    if !is_missing_rad(r.ghi_wh_m2) && r.ghi_wh_m2 >= 0.0 {
      let g = r.ghi_wh_m2 * kwh_scale
      m_ghi[m] = m_ghi[m] + g
      ann_ghi = ann_ghi + g
    }
    let pt = poa.poa_total_wh_m2 * kwh_scale
    let pb = poa.poa_beam_wh_m2 * kwh_scale
    let pd = poa.poa_sky_diffuse_wh_m2 * kwh_scale
    let pg = poa.poa_ground_diffuse_wh_m2 * kwh_scale
    m_tot[m] = m_tot[m] + pt
    m_beam[m] = m_beam[m] + pb
    m_diff[m] = m_diff[m] + pd
    m_gnd[m] = m_gnd[m] + pg
    ann_tot = ann_tot + pt
    ann_beam = ann_beam + pb
    ann_diff = ann_diff + pd
    ann_gnd = ann_gnd + pg
    if poa.poa_total_wh_m2 > m_max[m] {
      m_max[m] = poa.poa_total_wh_m2
    }
    if poa.poa_total_wh_m2 > ann_max {
      ann_max = poa.poa_total_wh_m2
    }
  }

  let monthly : Array[MonthlyTiltedSolar] = Array(capacity=12)
  for m in 0..<12 {
    monthly.push({
      month: m + 1,
      record_count: m_rec[m],
      ghi_kwh_m2: m_ghi[m],
      poa_total_kwh_m2: m_tot[m],
      poa_beam_kwh_m2: m_beam[m],
      poa_diffuse_kwh_m2: m_diff[m],
      poa_ground_kwh_m2: m_gnd[m],
      max_poa_wh_m2: m_max[m],
    })
  }

  let days_equiv = if doc.records.length() > 0 {
    doc.records.length().to_double() / (24.0 * rph.to_double())
  } else {
    365.0
  }
  let gain_pct = if ann_ghi > 1.0e-9 {
    100.0 * (ann_tot - ann_ghi) / ann_ghi
  } else {
    0.0
  }

  Ok({
    tilt_deg,
    surface_azimuth_deg,
    default_albedo,
    model,
    record_count: doc.records.length(),
    annual_ghi_kwh_m2: ann_ghi,
    annual_poa_total_kwh_m2: ann_tot,
    annual_poa_beam_kwh_m2: ann_beam,
    annual_poa_diffuse_kwh_m2: ann_diff,
    annual_poa_ground_kwh_m2: ann_gnd,
    poa_peak_sun_hours: if days_equiv > 0.0 {
      ann_tot / days_equiv
    } else {
      0.0
    },
    max_poa_wh_m2: ann_max,
    transposition_gain_pct: gain_pct,
    monthly,
  })
}

///|
/// Classify DOE/NREL 10 m reference mean wind power density (`W/m²`) into Wind Power Class `1..7`.
fn classify_nrel_wind_power_10m(mean_wpd : Double) -> Int32 {
  if mean_wpd <= 100.0 {
    1
  } else if mean_wpd <= 150.0 {
    2
  } else if mean_wpd <= 200.0 {
    3
  } else if mean_wpd <= 250.0 {
    4
  } else if mean_wpd <= 300.0 {
    5
  } else if mean_wpd <= 400.0 {
    6
  } else {
    7
  }
}

///|
/// Compute moist-air-density-corrected hourly and annual wind power density (`0.5 * rho * v^3`,
/// `W/m²` and `kWh/m²/yr`) using ASHRAE Ch. 1 moist-air density at each hour's temperature,
/// humidity, and barometric station pressure.
pub fn compute_wind_power_density(
  doc : EpwDocument,
) -> Result[WindPowerReport, EpwError] {
  let rph = if doc.data_periods.records_per_hour > 0 {
    doc.data_periods.records_per_hour
  } else {
    1
  }
  let kwh_scale = 1.0 / (1000.0 * rph.to_double())
  let p_isa = isa_standard_pressure_pa(doc.location.elevation_m)

  let m_cnt : FixedArray[Int32] = FixedArray::make(12, 0)
  let m_rho : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_ws : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_wpd : FixedArray[Double] = FixedArray::make(12, 0.0)
  let m_kwh : FixedArray[Double] = FixedArray::make(12, 0.0)

  let mut valid = 0
  let mut sum_rho = 0.0
  let mut sum_ws = 0.0
  let mut sum_wpd = 0.0
  let mut max_wpd = 0.0
  let mut ann_kwh = 0.0

  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    if r.month < 1 ||
      r.month > 12 ||
      is_missing_wind_speed(r.wind_speed_ms) ||
      r.wind_speed_ms < 0.0 {
      continue
    }
    let db = if is_missing_temp(r.dry_bulb_c) { 15.0 } else { r.dry_bulb_c }
    let dp = if !is_missing_temp(r.dew_point_c) {
      if r.dew_point_c > db {
        db
      } else {
        r.dew_point_c
      }
    } else if !is_missing_rh(r.rel_humidity_pct) {
      dew_point_from_db_rh(db, r.rel_humidity_pct)
    } else {
      db - 5.0
    }
    let p = if is_missing_pressure(r.atmos_pressure_pa) {
      p_isa
    } else {
      r.atmos_pressure_pa
    }
    let w = humidity_ratio(sat_vapor_pressure_pa(dp), p)
    let rho = moist_air_density_kg_m3(db, w, p)
    let ws = r.wind_speed_ms
    let wpd = 0.5 * rho * ws * ws * ws
    let kwh = wpd * kwh_scale

    let m = r.month - 1
    m_cnt[m] = m_cnt[m] + 1
    m_rho[m] = m_rho[m] + rho
    m_ws[m] = m_ws[m] + ws
    m_wpd[m] = m_wpd[m] + wpd
    m_kwh[m] = m_kwh[m] + kwh

    valid = valid + 1
    sum_rho = sum_rho + rho
    sum_ws = sum_ws + ws
    sum_wpd = sum_wpd + wpd
    ann_kwh = ann_kwh + kwh
    if wpd > max_wpd {
      max_wpd = wpd
    }
  }

  if valid == 0 {
    return Err(
      InvalidParameter(
        "Cannot compute wind power density: zero valid wind speed records",
      ),
    )
  }

  let monthly : Array[MonthlyWindPower] = Array(capacity=12)
  for m in 0..<12 {
    let cnt = m_cnt[m]
    let d = if cnt > 0 { cnt.to_double() } else { 1.0 }
    monthly.push({
      month: m + 1,
      valid_hours: cnt,
      mean_air_density_kg_m3: if cnt > 0 {
        m_rho[m] / d
      } else {
        0.0
      },
      mean_wind_speed_ms: if cnt > 0 {
        m_ws[m] / d
      } else {
        0.0
      },
      mean_wind_power_density_w_m2: if cnt > 0 {
        m_wpd[m] / d
      } else {
        0.0
      },
      wind_energy_kwh_m2: m_kwh[m],
    })
  }

  let vd = valid.to_double()
  let mean_wpd = sum_wpd / vd
  Ok({
    valid_hours: valid,
    mean_air_density_kg_m3: sum_rho / vd,
    mean_wind_speed_ms: sum_ws / vd,
    mean_wind_power_density_w_m2: mean_wpd,
    max_wind_power_density_w_m2: max_wpd,
    annual_wind_energy_kwh_m2: ann_kwh,
    nrel_wind_class: classify_nrel_wind_power_10m(mean_wpd),
    monthly,
  })
}
