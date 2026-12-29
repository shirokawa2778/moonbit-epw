///|
/// Convert temperature from Celsius (`°C`) to Fahrenheit (`°F`).
pub fn celsius_to_fahrenheit(c : Double) -> Double {
  c * 1.8 + 32.0
}

///|
/// Convert temperature from Fahrenheit (`°F`) to Celsius (`°C`).
pub fn fahrenheit_to_celsius(f : Double) -> Double {
  (f - 32.0) / 1.8
}

///|
/// Convert a temperature difference (or degree-days value) from `°C` to `°F`.
pub fn delta_c_to_f(dc : Double) -> Double {
  dc * 1.8
}

///|
/// Convert a temperature difference (or degree-days value) from `°F` to `°C`.
pub fn delta_f_to_c(df : Double) -> Double {
  df / 1.8
}

///|
/// Compute International Standard Atmosphere (ISA, ISO 2533) barometric pressure (`Pa`) at `elevation_m`.
pub fn isa_standard_pressure_pa(elevation_m : Double) -> Double {
  let base = 1.0 - 2.25577e-5 * elevation_m
  let clamped = if base < 0.05 { 0.05 } else { base }
  101325.0 * @math.pow(clamped, 5.25588)
}

///|
/// Compute Spencer (1971) / NOAA solar position for a given calendar hour and geographic site.
/// `hour` uses EPW 1..24 convention; for `records_per_hour == 1`, solar geometry is evaluated at the
/// hourly interval midpoint `hour - 0.5`.
pub fn compute_solar_position(
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
  latitude_deg : Double,
  longitude_deg : Double,
  time_zone_hr : Double,
  is_leap : Bool,
  records_per_hour~ : Int32 = 1,
) -> SolarPosition {
  let doy = day_of_year(month, day, is_leap)
  let days_yr = if is_leap { 366.0 } else { 365.0 }
  let rph = if records_per_hour > 0 { records_per_hour } else { 1 }
  let local_hour = if rph == 1 {
    hour.to_double() - 0.5
  } else {
    let step_min = 60.0 / rph.to_double()
    (hour - 1).to_double() + (minute.to_double() - 0.5 * step_min) / 60.0
  }
  let gamma = 2.0 *
    PI /
    days_yr *
    ((doy - 1).to_double() + (local_hour - 12.0) / 24.0)
  let cos_g = @math.cos(gamma)
  let sin_g = @math.sin(gamma)
  let cos_2g = @math.cos(2.0 * gamma)
  let sin_2g = @math.sin(2.0 * gamma)
  let cos_3g = @math.cos(3.0 * gamma)
  let sin_3g = @math.sin(3.0 * gamma)

  let eot_min = 229.18 *
    (
      0.000075 +
      0.001868 * cos_g -
      0.032077 * sin_g -
      0.014615 * cos_2g -
      0.040849 * sin_2g
    )
  let decl_rad = 0.006918 -
    0.399912 * cos_g +
    0.070257 * sin_g -
    0.006758 * cos_2g +
    0.000907 * sin_2g -
    0.002697 * cos_3g +
    0.00148 * sin_3g

  let time_offset_min = eot_min + 4.0 * longitude_deg - 60.0 * time_zone_hr
  let tst_min = local_hour * 60.0 + time_offset_min
  let hour_angle_deg = tst_min / 4.0 - 180.0
  let hour_angle_rad = hour_angle_deg * DEG_TO_RAD

  let lat_rad = latitude_deg * DEG_TO_RAD
  let sin_lat = @math.sin(lat_rad)
  let cos_lat = @math.cos(lat_rad)
  let sin_dec = @math.sin(decl_rad)
  let cos_dec = @math.cos(decl_rad)
  let sin_ha = @math.sin(hour_angle_rad)
  let cos_ha = @math.cos(hour_angle_rad)

  // Exact topocentric East-North-Up (ENU) solar unit vector (singularity-free worldwide)
  let sun_e = -cos_dec * sin_ha
  let sun_n = cos_lat * sin_dec - sin_lat * cos_dec * cos_ha
  let raw_cos_z = sin_lat * sin_dec + cos_lat * cos_dec * cos_ha
  let cos_z = if raw_cos_z > 1.0 {
    1.0
  } else if raw_cos_z < -1.0 {
    -1.0
  } else {
    raw_cos_z
  }
  let zenith_deg = @math.acos(cos_z) * RAD_TO_DEG
  let altitude_deg = 90.0 - zenith_deg
  let az_raw = if sun_e.abs() < 1.0e-15 && sun_n.abs() < 1.0e-15 {
    if latitude_deg >= 0.0 {
      180.0
    } else {
      0.0
    }
  } else {
    @math.atan2(sun_e, sun_n) * RAD_TO_DEG
  }
  let azimuth_deg = if az_raw < 0.0 {
    az_raw + 360.0
  } else if az_raw >= 360.0 {
    az_raw - 360.0
  } else {
    az_raw
  }

  let e0 = 1.000110 +
    0.034221 * cos_g +
    0.001280 * sin_g +
    0.000719 * cos_2g +
    0.000077 * sin_2g
  let ext_dir = SOLAR_CONSTANT_W_M2 * e0
  let ext_hor = if cos_z > 0.0 { ext_dir * cos_z } else { 0.0 }

  {
    day_of_year: doy,
    local_hour,
    declination_rad: decl_rad,
    equation_of_time_min: eot_min,
    hour_angle_rad,
    cos_zenith: cos_z,
    zenith_deg,
    altitude_deg,
    azimuth_deg,
    extraterrestrial_dir_w_m2: ext_dir,
    extraterrestrial_hor_w_m2: ext_hor,
  }
}

///|
/// Convenience wrapper evaluating solar geometry for a specific `EpwRecord` within an `EpwDocument`.
pub fn solar_position_for_record(
  doc : EpwDocument,
  rec : EpwRecord,
) -> SolarPosition {
  compute_solar_position(
    rec.month,
    rec.day,
    rec.hour,
    rec.minute,
    doc.location.latitude_deg,
    doc.location.longitude_deg,
    doc.location.time_zone_hr,
    doc.holidays_dst.leap_year_observed,
    records_per_hour=doc.data_periods.records_per_hour,
  )
}

///|
/// Compute the hourly clearness index `k_t = GHI / ETR_h` safely (returns `0.0` at night or when `ETR_h <= 0`).
pub fn compute_clearness_index(
  ghi_wh_m2 : Double,
  sp : SolarPosition,
) -> Double {
  if sp.extraterrestrial_hor_w_m2 <= 1.0e-9 ||
    ghi_wh_m2 <= 0.0 ||
    is_missing_rad(ghi_wh_m2) {
    return 0.0
  }
  ghi_wh_m2 / sp.extraterrestrial_hor_w_m2
}

///|
/// Saturation water-vapor pressure `e_s(T)` (`Pa`) via Alduchov & Eskridge (1996) Magnus-Tetens formula.
pub fn sat_vapor_pressure_pa(temp_c : Double) -> Double {
  610.94 * @math.exp(17.625 * temp_c / (temp_c + 243.04))
}

///|
/// Compute relative humidity (`%`, clamped to `[0, 100]`) from dry-bulb and dew-point temperatures (`°C`).
pub fn rh_from_db_dp(dry_bulb_c : Double, dew_point_c : Double) -> Double {
  let es_db = sat_vapor_pressure_pa(dry_bulb_c)
  let es_dp = sat_vapor_pressure_pa(dew_point_c)
  if es_db <= 0.0 {
    return 0.0
  }
  let rh = 100.0 * es_dp / es_db
  if rh < 0.0 {
    0.0
  } else if rh > 100.0 {
    100.0
  } else {
    rh
  }
}

///|
/// Compute dew-point temperature (`°C`) from dry-bulb temperature (`°C`) and relative humidity (`%`).
pub fn dew_point_from_db_rh(
  dry_bulb_c : Double,
  rel_humidity_pct : Double,
) -> Double {
  let rh_clamped = if rel_humidity_pct < 0.01 {
    0.01
  } else if rel_humidity_pct > 100.0 {
    100.0
  } else {
    rel_humidity_pct
  }
  let alpha = @math.ln(rh_clamped / 100.0) +
    17.625 * dry_bulb_c / (dry_bulb_c + 243.04)
  243.04 * alpha / (17.625 - alpha)
}

///|
/// Moist-air humidity ratio `W` (`kg_water / kg_dry_air`) from vapor pressure and barometric pressure (`Pa`).
pub fn humidity_ratio(
  vapor_pressure_pa : Double,
  pressure_pa : Double,
) -> Double {
  let p = if pressure_pa < 10000.0 { 101325.0 } else { pressure_pa }
  let pv_max = 0.99 * p
  let pv = if vapor_pressure_pa < 0.0 {
    0.0
  } else if vapor_pressure_pa > pv_max {
    pv_max
  } else {
    vapor_pressure_pa
  }
  0.621945 * pv / (p - pv)
}

///|
/// Compute tilted-surface Plane-of-Array (POA) solar irradiance (`Wh/m²`) for a collector with
/// `tilt_deg` (`0..180°`, `0=horizontal`, `90=vertical facade`) and `surface_azimuth_deg`
/// (`0=N, 90=E, 180=S, 270=W`) using either Liu-Jordan (`Isotropic`) or Hay-Davies (`HayDavies`).
pub fn compute_poa_irradiance(
  sp : SolarPosition,
  ghi_wh_m2 : Double,
  dni_wh_m2 : Double,
  dhi_wh_m2 : Double,
  tilt_deg : Double,
  surface_azimuth_deg : Double,
  albedo~ : Double = 0.2,
  model~ : PoaModel = HayDavies,
) -> PoaIrradiance {
  let beta = tilt_deg * DEG_TO_RAD
  let gamma = surface_azimuth_deg * DEG_TO_RAD
  let sin_b = @math.sin(beta)
  let cos_b = @math.cos(beta)
  let sin_z_sq = 1.0 - sp.cos_zenith * sp.cos_zenith
  let sin_z = if sin_z_sq > 0.0 { sin_z_sq.sqrt() } else { 0.0 }
  let az_rad = sp.azimuth_deg * DEG_TO_RAD

  // Exact ENU dot product: s · n = cos(z)*cos(beta) + sin(z)*sin(beta)*cos(az_sun - az_surf)
  let raw_cos_aoi = sp.cos_zenith * cos_b +
    sin_z * sin_b * @math.cos(az_rad - gamma)
  let cos_aoi = if raw_cos_aoi > 1.0 {
    1.0
  } else if raw_cos_aoi < -1.0 {
    -1.0
  } else {
    raw_cos_aoi
  }
  let aoi_deg = @math.acos(cos_aoi) * RAD_TO_DEG

  let ghi = if ghi_wh_m2 > 0.0 && !is_missing_rad(ghi_wh_m2) {
    ghi_wh_m2
  } else {
    0.0
  }
  let dni = if dni_wh_m2 > 0.0 && !is_missing_rad(dni_wh_m2) {
    dni_wh_m2
  } else {
    0.0
  }
  let dhi = if dhi_wh_m2 > 0.0 && !is_missing_rad(dhi_wh_m2) {
    dhi_wh_m2
  } else {
    0.0
  }
  let rho = if albedo < 0.0 { 0.0 } else if albedo > 1.0 { 1.0 } else { albedo }

  let poa_beam = if sp.cos_zenith > 0.0 && cos_aoi > 0.0 {
    dni * cos_aoi
  } else {
    0.0
  }
  let iso_factor = 0.5 * (1.0 + cos_b)
  let poa_sky_diffuse = match model {
    Isotropic => dhi * iso_factor
    HayDavies =>
      if sp.cos_zenith <= 0.0 || sp.extraterrestrial_dir_w_m2 <= 1.0e-9 {
        dhi * iso_factor
      } else {
        let ai_raw = dni / sp.extraterrestrial_dir_w_m2
        let ai = if ai_raw < 0.0 {
          0.0
        } else if ai_raw > 1.0 {
          1.0
        } else {
          ai_raw
        }
        let cos_z_eff = if sp.cos_zenith > 0.087 {
          sp.cos_zenith
        } else {
          0.087
        }
        let rb = if cos_aoi > 0.0 { cos_aoi / cos_z_eff } else { 0.0 }
        dhi * (ai * rb + (1.0 - ai) * iso_factor)
      }
  }
  let poa_ground_diffuse = ghi * rho * 0.5 * (1.0 - cos_b)
  let poa_total = poa_beam + poa_sky_diffuse + poa_ground_diffuse

  {
    aoi_deg,
    cos_aoi,
    poa_beam_wh_m2: poa_beam,
    poa_sky_diffuse_wh_m2: poa_sky_diffuse,
    poa_ground_diffuse_wh_m2: poa_ground_diffuse,
    poa_total_wh_m2: poa_total,
  }
}

///|
/// Moist-air specific enthalpy `h` (`kJ/kg_dry_air`) per ASHRAE Fundamentals.
pub fn moist_air_enthalpy_kj_kg(dry_bulb_c : Double, w : Double) -> Double {
  1.006 * dry_bulb_c + w * (2501.0 + 1.86 * dry_bulb_c)
}

///|
/// Moist-air specific volume `v` (`m³/kg_dry_air`) per ASHRAE Fundamentals Ch. 1 (`R_da = 287.042 J/(kg·K)`).
pub fn moist_air_specific_volume_m3_kg(
  dry_bulb_c : Double,
  w : Double,
  pressure_pa : Double,
) -> Double {
  let p = if pressure_pa < 10000.0 || is_missing_pressure(pressure_pa) {
    101325.0
  } else {
    pressure_pa
  }
  let t_k = dry_bulb_c + 273.15
  let t_safe = if t_k < 50.0 { 50.0 } else { t_k }
  let w_safe = if w < 0.0 { 0.0 } else { w }
  287.042 * t_safe * (1.0 + 1.607858 * w_safe) / p
}

///|
/// Moist-air density `rho` (`kg/m³`) = `(1 + W) / v` per ASHRAE Fundamentals Ch. 1.
pub fn moist_air_density_kg_m3(
  dry_bulb_c : Double,
  w : Double,
  pressure_pa : Double,
) -> Double {
  let w_safe = if w < 0.0 { 0.0 } else { w }
  let v = moist_air_specific_volume_m3_kg(dry_bulb_c, w_safe, pressure_pa)
  (1.0 + w_safe) / v
}

///|
/// Solve thermodynamic wet-bulb temperature (`°C`) from `(dry_bulb_c, dew_point_c, pressure_pa)`
/// using the exact ASHRAE Fundamentals adiabatic-saturation balance solved by monotone bisection (`< 1e-13 °C`).
pub fn wet_bulb_temperature_c(
  dry_bulb_c : Double,
  dew_point_c : Double,
  pressure_pa : Double,
) -> Double {
  let p = if pressure_pa < 10000.0 || is_missing_pressure(pressure_pa) {
    101325.0
  } else {
    pressure_pa
  }
  let dp = if dew_point_c > dry_bulb_c { dry_bulb_c } else { dew_point_c }
  if (dry_bulb_c - dp).abs() < 1.0e-12 {
    return dry_bulb_c
  }
  let pv = sat_vapor_pressure_pa(dp)
  let w = humidity_ratio(pv, p)
  let mut lo = dp
  let mut hi = dry_bulb_c
  for _ in 0..<64 {
    let mid = 0.5 * (lo + hi)
    let ws = humidity_ratio(sat_vapor_pressure_pa(mid), p)
    let f = (2501.0 - 2.326 * mid) * ws -
      1.006 * (dry_bulb_c - mid) -
      (2501.0 + 1.86 * dry_bulb_c - 4.186 * mid) * w
    if f < 0.0 {
      lo = mid
    } else {
      hi = mid
    }
  }
  0.5 * (lo + hi)
}

///|
/// Evaluate full psychrometric state from dry-bulb (`°C`), dew-point (`°C`), and barometric pressure (`Pa`).
pub fn compute_psychro_state(
  dry_bulb_c : Double,
  dew_point_c : Double,
  pressure_pa : Double,
) -> PsychroState {
  let p = if pressure_pa < 10000.0 || is_missing_pressure(pressure_pa) {
    101325.0
  } else {
    pressure_pa
  }
  let es = sat_vapor_pressure_pa(dry_bulb_c)
  let dp_eff = if dew_point_c > dry_bulb_c { dry_bulb_c } else { dew_point_c }
  let pv = sat_vapor_pressure_pa(dp_eff)
  let rh = rh_from_db_dp(dry_bulb_c, dp_eff)
  let w = humidity_ratio(pv, p)
  let h = moist_air_enthalpy_kj_kg(dry_bulb_c, w)
  let wb = wet_bulb_temperature_c(dry_bulb_c, dp_eff, p)
  let spec_vol = moist_air_specific_volume_m3_kg(dry_bulb_c, w, p)
  let rho = (1.0 + w) / spec_vol
  {
    dry_bulb_c,
    dew_point_c: dp_eff,
    wet_bulb_c: wb,
    rel_humidity_pct: rh,
    sat_vapor_pressure_pa: es,
    vapor_pressure_pa: pv,
    humidity_ratio_kg_kg: w,
    enthalpy_kj_kg: h,
    specific_volume_m3_kg: spec_vol,
    air_density_kg_m3: rho,
  }
}
