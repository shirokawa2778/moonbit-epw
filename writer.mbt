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
