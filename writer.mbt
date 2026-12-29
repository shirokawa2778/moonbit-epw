///|
fn write_opt_double(sb : StringBuilder, v : Double?) -> Unit {
  match v {
    Some(x) => sb.write_string(x.to_string())
    None => ()
  }
}

///|
/// Losslessly serialize a complete `EpwDocument` (all 8 normative headers + all 35 hourly columns)
/// into canonical LF-terminated U.S. DOE EnergyPlus Weather (`.epw`) text.
pub fn serialize_epw(doc : EpwDocument) -> String {
  let est_cap = 1024 + doc.records.length() * 160
  let sb = StringBuilder(capacity=est_cap)

  // Header 1: LOCATION
  let loc = doc.location
  sb.write_string("LOCATION,")
  sb.write_string(loc.city)
  sb.write_char(',')
  sb.write_string(loc.state_province)
  sb.write_char(',')
  sb.write_string(loc.country)
  sb.write_char(',')
  sb.write_string(loc.data_source)
  sb.write_char(',')
  sb.write_string(loc.wmo_number)
  sb.write_char(',')
  sb.write_string(loc.latitude_deg.to_string())
  sb.write_char(',')
  sb.write_string(loc.longitude_deg.to_string())
  sb.write_char(',')
  sb.write_string(loc.time_zone_hr.to_string())
  sb.write_char(',')
  sb.write_string(loc.elevation_m.to_string())
  sb.write_char('\n')

  // Header 2: DESIGN CONDITIONS
  let dc = doc.design_conditions
  sb.write_string("DESIGN CONDITIONS,")
  sb.write_string(dc.count.to_string())
  if dc.count > 0 {
    sb.write_char(',')
    sb.write_string(dc.source_name)
    for i in 0..<dc.raw_tokens.length() {
      sb.write_char(',')
      sb.write_string(dc.raw_tokens[i])
    }
  }
  sb.write_char('\n')

  // Header 3: TYPICAL/EXTREME PERIODS
  let tep = doc.typical_extreme_periods.periods
  sb.write_string("TYPICAL/EXTREME PERIODS,")
  sb.write_string(tep.length().to_string())
  for i in 0..<tep.length() {
    let p = tep[i]
    sb.write_char(',')
    sb.write_string(p.name)
    sb.write_char(',')
    sb.write_string(p.period_type)
    sb.write_char(',')
    sb.write_string(p.start_date)
    sb.write_char(',')
    sb.write_string(p.end_date)
  }
  sb.write_char('\n')

  // Header 4: GROUND TEMPERATURES
  let gt = doc.ground_temperatures.depths
  sb.write_string("GROUND TEMPERATURES,")
  sb.write_string(gt.length().to_string())
  for i in 0..<gt.length() {
    let d = gt[i]
    sb.write_char(',')
    sb.write_string(d.depth_m.to_string())
    sb.write_char(',')
    write_opt_double(sb, d.conductivity_w_mk)
    sb.write_char(',')
    write_opt_double(sb, d.density_kg_m3)
    sb.write_char(',')
    write_opt_double(sb, d.specific_heat_j_kgk)
    for m in 0..<12 {
      sb.write_char(',')
      let val = if m < d.monthly_temp_c.length() {
        d.monthly_temp_c[m]
      } else {
        0.0
      }
      sb.write_string(val.to_string())
    }
  }
  sb.write_char('\n')

  // Header 5: HOLIDAYS/DAYLIGHT SAVINGS
  let hdst = doc.holidays_dst
  sb.write_string("HOLIDAYS/DAYLIGHT SAVINGS,")
  sb.write_string(if hdst.leap_year_observed { "Yes" } else { "No" })
  sb.write_char(',')
  sb.write_string(hdst.dst_start)
  sb.write_char(',')
  sb.write_string(hdst.dst_end)
  sb.write_char(',')
  sb.write_string(hdst.holidays.length().to_string())
  for i in 0..<hdst.holidays.length() {
    let h = hdst.holidays[i]
    sb.write_char(',')
    sb.write_string(h.name)
    sb.write_char(',')
    sb.write_string(h.date_spec)
  }
  sb.write_char('\n')

  // Header 6: COMMENTS 1
  sb.write_string("COMMENTS 1,")
  sb.write_string(doc.comments_1)
  sb.write_char('\n')

  // Header 7: COMMENTS 2
  sb.write_string("COMMENTS 2,")
  sb.write_string(doc.comments_2)
  sb.write_char('\n')

  // Header 8: DATA PERIODS
  let dp = doc.data_periods
  sb.write_string("DATA PERIODS,")
  sb.write_string(dp.periods.length().to_string())
  sb.write_char(',')
  sb.write_string(dp.records_per_hour.to_string())
  for i in 0..<dp.periods.length() {
    let p = dp.periods[i]
    sb.write_char(',')
    sb.write_string(p.name)
    sb.write_char(',')
    sb.write_string(p.start_day_of_week)
    sb.write_char(',')
    sb.write_string(p.start_date)
    sb.write_char(',')
    sb.write_string(p.end_date)
  }
  sb.write_char('\n')

  // Hourly 35-column weather data records
  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    sb.write_string(r.year.to_string())
    sb.write_char(',')
    sb.write_string(r.month.to_string())
    sb.write_char(',')
    sb.write_string(r.day.to_string())
    sb.write_char(',')
    sb.write_string(r.hour.to_string())
    sb.write_char(',')
    sb.write_string(r.minute.to_string())
    sb.write_char(',')
    sb.write_string(r.data_source_flags)
    sb.write_char(',')
    sb.write_string(r.dry_bulb_c.to_string())
    sb.write_char(',')
    sb.write_string(r.dew_point_c.to_string())
    sb.write_char(',')
    sb.write_string(r.rel_humidity_pct.to_string())
    sb.write_char(',')
    sb.write_string(r.atmos_pressure_pa.to_string())
    sb.write_char(',')
    sb.write_string(r.extraterrestrial_hor_rad.to_string())
    sb.write_char(',')
    sb.write_string(r.extraterrestrial_dir_rad.to_string())
    sb.write_char(',')
    sb.write_string(r.hor_ir_rad.to_string())
    sb.write_char(',')
    sb.write_string(r.ghi_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.dni_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.dhi_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.global_illum.to_string())
    sb.write_char(',')
    sb.write_string(r.direct_illum.to_string())
    sb.write_char(',')
    sb.write_string(r.diffuse_illum.to_string())
    sb.write_char(',')
    sb.write_string(r.zenith_lum.to_string())
    sb.write_char(',')
    sb.write_string(r.wind_dir_deg.to_string())
    sb.write_char(',')
    sb.write_string(r.wind_speed_ms.to_string())
    sb.write_char(',')
    sb.write_string(r.total_sky_cover.to_string())
    sb.write_char(',')
    sb.write_string(r.opaque_sky_cover.to_string())
    sb.write_char(',')
    sb.write_string(r.visibility_km.to_string())
    sb.write_char(',')
    sb.write_string(r.ceiling_height_m.to_string())
    sb.write_char(',')
    sb.write_string(r.present_weather_obs.to_string())
    sb.write_char(',')
    sb.write_string(r.present_weather_codes)
    sb.write_char(',')
    sb.write_string(r.precipitable_water_mm.to_string())
    sb.write_char(',')
    sb.write_string(r.aerosol_opt_depth.to_string())
    sb.write_char(',')
    sb.write_string(r.snow_depth_cm.to_string())
    sb.write_char(',')
    sb.write_string(r.days_since_snow.to_string())
    sb.write_char(',')
    sb.write_string(r.albedo.to_string())
    sb.write_char(',')
    sb.write_string(r.liquid_precip_mm.to_string())
    sb.write_char(',')
    sb.write_string(r.liquid_precip_qty_hr.to_string())
    sb.write_char('\n')
  }

  sb.to_string()
}

///|
fn write_pad2(sb : StringBuilder, n : Int32) -> Unit {
  if n >= 0 && n < 10 {
    sb.write_char('0')
  }
  sb.write_string(n.to_string())
}

///|
fn write_pad4(sb : StringBuilder, n : Int32) -> Unit {
  if n >= 0 && n < 10 {
    sb.write_string("000")
  } else if n >= 0 && n < 100 {
    sb.write_string("00")
  } else if n >= 0 && n < 1000 {
    sb.write_char('0')
  }
  sb.write_string(n.to_string())
}

///|
fn fmt_csv_fixed(x : Double, decimals : Int32) -> String {
  if x.is_nan() || x.is_inf() {
    return "0.0"
  }
  let d = if decimals < 0 { 0 } else if decimals > 6 { 6 } else { decimals }
  let iscale : Int64 = match d {
    0 => 1L
    1 => 10L
    2 => 100L
    3 => 1000L
    4 => 10000L
    5 => 100000L
    _ => 1000000L
  }
  let neg = x < 0.0
  let scaled = (x.abs() * iscale.to_double() + 0.5).floor().to_int64()
  let int_part = scaled / iscale
  let frac_part = scaled % iscale
  let sb = StringBuilder(capacity=24)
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
/// Export an `EpwDocument` into a clean, analysis-ready hourly CSV table containing derived
/// psychrometrics (wet-bulb, humidity ratio, enthalpy, moist-air density), solar geometry
/// (altitude, azimuth), wind power density, and optional tilted Plane-of-Array (POA) irradiance.
/// Derived columns use deterministic fixed-precision decimal formatting for byte-identical output
/// across JavaScript, Wasm-GC, and Native backends.
pub fn export_hourly_csv(
  doc : EpwDocument,
  tilt_deg? : Double,
  surface_azimuth_deg~ : Double = 180.0,
  default_albedo~ : Double = 0.2,
  model~ : PoaModel = HayDavies,
) -> String {
  let include_poa = match tilt_deg {
    Some(_) => true
    None => false
  }
  let beta = match tilt_deg {
    Some(v) => v
    None => 0.0
  }
  let est_cap = 256 +
    doc.records.length() * (if include_poa { 180 } else { 140 })
  let sb = StringBuilder(capacity=est_cap)
  sb.write_string(
    "timestamp,dry_bulb_c,dew_point_c,wet_bulb_c,rel_humidity_pct,pressure_pa,humidity_ratio_kg_kg,enthalpy_kj_kg,air_density_kg_m3,solar_altitude_deg,solar_azimuth_deg,ghi_wh_m2,dni_wh_m2,dhi_wh_m2,wind_dir_deg,wind_speed_ms,wind_power_w_m2",
  )
  if include_poa {
    sb.write_string(
      ",poa_total_wh_m2,poa_beam_wh_m2,poa_diffuse_wh_m2,poa_ground_wh_m2",
    )
  }
  sb.write_char('\n')

  let p_isa = isa_standard_pressure_pa(doc.location.elevation_m)
  for i in 0..<doc.records.length() {
    let r = doc.records[i]
    write_pad4(sb, r.year)
    sb.write_char('-')
    write_pad2(sb, r.month)
    sb.write_char('-')
    write_pad2(sb, r.day)
    sb.write_char('T')
    write_pad2(sb, r.hour)
    sb.write_char(':')
    write_pad2(sb, r.minute)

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
    let ps = compute_psychro_state(db, dp, p)
    let sp = solar_position_for_record(doc, r)
    let ws_eff = if !is_missing_wind_speed(r.wind_speed_ms) &&
      r.wind_speed_ms >= 0.0 {
      r.wind_speed_ms
    } else {
      0.0
    }
    let wpd = 0.5 * ps.air_density_kg_m3 * ws_eff * ws_eff * ws_eff

    sb.write_char(',')
    sb.write_string(r.dry_bulb_c.to_string())
    sb.write_char(',')
    sb.write_string(r.dew_point_c.to_string())
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(ps.wet_bulb_c, 4))
    sb.write_char(',')
    sb.write_string(r.rel_humidity_pct.to_string())
    sb.write_char(',')
    sb.write_string(r.atmos_pressure_pa.to_string())
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(ps.humidity_ratio_kg_kg, 6))
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(ps.enthalpy_kj_kg, 4))
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(ps.air_density_kg_m3, 5))
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(sp.altitude_deg, 4))
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(sp.azimuth_deg, 4))
    sb.write_char(',')
    sb.write_string(r.ghi_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.dni_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.dhi_wh_m2.to_string())
    sb.write_char(',')
    sb.write_string(r.wind_dir_deg.to_string())
    sb.write_char(',')
    sb.write_string(r.wind_speed_ms.to_string())
    sb.write_char(',')
    sb.write_string(fmt_csv_fixed(wpd, 4))

    if include_poa {
      let alb = if !is_missing_albedo(r.albedo) &&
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
        beta,
        surface_azimuth_deg,
        albedo=alb,
        model~,
      )
      sb.write_char(',')
      sb.write_string(fmt_csv_fixed(poa.poa_total_wh_m2, 3))
      sb.write_char(',')
      sb.write_string(fmt_csv_fixed(poa.poa_beam_wh_m2, 3))
      sb.write_char(',')
      sb.write_string(fmt_csv_fixed(poa.poa_sky_diffuse_wh_m2, 3))
      sb.write_char(',')
      sb.write_string(fmt_csv_fixed(poa.poa_ground_diffuse_wh_m2, 3))
    }
    sb.write_char('\n')
  }
  sb.to_string()
}
