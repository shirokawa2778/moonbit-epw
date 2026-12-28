///|
fn round1(x : Double) -> Double {
  (x * 10.0 + (if x >= 0.0 { 0.5 } else { -0.5 })).trunc() / 10.0
}

///|
fn round0(x : Double) -> Double {
  (x + (if x >= 0.0 { 0.5 } else { -0.5 })).trunc()
}

///|
fn build_synthetic_climate(
  city : String,
  state : String,
  country : String,
  wmo : String,
  lat : Double,
  lon : Double,
  tz : Double,
  elev : Double,
  year : Int32,
  is_leap : Bool,
  t_mean : Double,
  t_season_amp : Double,
  t_diurnal_amp : Double,
  dp_depress_base : Double,
  clear_sky_kt : Double,
  prevailing_dir_deg : Double,
  base_wind_ms : Double,
  solar_scale : Double,
  snow_cold_thresh_c : Double,
  comment1 : String,
) -> EpwDocument {
  let days_total = if is_leap { 366 } else { 365 }
  let records : Array[EpwRecord] = Array(capacity=days_total * 24)
  let p_std = isa_standard_pressure_pa(elev)
  let flags = "?9?9?9?9E0?9?9?9?9?9?9?9?9?9?9?9?9?9?9?9*9*9?9*9"

  // Ground temperature profiles at 0.5m, 2.0m, 4.0m using analytical Kusuda damped sinusoid
  let depths_arr : Array[EpwGroundTemperatureDepth] = []
  let depth_specs : Array[(Double, Double, Double)] = [
    (0.5, 0.72, 0.35),
    (2.0, 0.45, 0.95),
    (4.0, 0.22, 1.65),
  ]
  let hemi_sign = if lat < 0.0 { -1.0 } else { 1.0 }
  for ds_i in 0..<depth_specs.length() {
    let (dm, damp, lag_rad) = depth_specs[ds_i]
    let mtemps : Array[Double] = Array(capacity=12)
    for m in 0..<12 {
      let ang = 2.0 * PI * (m.to_double() - 0.5) / 12.0 - lag_rad
      let tg = round1(t_mean - hemi_sign * t_season_amp * damp * @math.cos(ang))
      mtemps.push(tg)
    }
    depths_arr.push({
      depth_m: dm,
      conductivity_w_mk: Some(1.3),
      density_kg_m3: Some(1800.0),
      specific_heat_j_kgk: Some(1080.0),
      monthly_temp_c: mtemps,
    })
  }

  let mut doy_acc = 0
  for month in 1..<=12 {
    let dim = days_in_month_flag(month, is_leap)
    for day in 1..<=dim {
      doy_acc = doy_acc + 1
      let season_phase = 2.0 *
        PI *
        (doy_acc.to_double() - 15.0) /
        days_total.to_double()
      // Multi-day synoptic weather wave (~5.7-day and ~13.3-day periods)
      let synoptic = 2.2 * @math.sin(2.0 * PI * doy_acc.to_double() / 5.7) +
        1.4 * @math.cos(2.0 * PI * doy_acc.to_double() / 13.3)
      let cloud_wave = 0.5 +
        0.5 * @math.sin(2.0 * PI * doy_acc.to_double() / 4.3 + 0.7)
      let daily_base_t = t_mean -
        hemi_sign * t_season_amp * @math.cos(season_phase) +
        synoptic

      for hour in 1..<=24 {
        // Diurnal curve peaks near local hour 15:00, trough near 05:00
        let diurnal_phase = 2.0 * PI * (hour.to_double() - 15.0) / 24.0
        let db = round1(daily_base_t + t_diurnal_amp * @math.cos(diurnal_phase))
        let dp_depress = dp_depress_base +
          0.35 * t_diurnal_amp * (0.5 + 0.5 * @math.cos(diurnal_phase))
        let dp_raw = db - (if dp_depress < 1.2 { 1.2 } else { dp_depress })
        let dp = round1(dp_raw)
        let rh = round1(rh_from_db_dp(db, dp))

        // Realistic barometric variation around ISA altitude pressure (+/- 1.2%)
        let p_var = 900.0 * @math.sin(2.0 * PI * doy_acc.to_double() / 6.1) +
          180.0 * @math.cos(diurnal_phase)
        let press = round0(p_std + p_var)

        let sp = compute_solar_position(
          month, day, hour, 60, lat, lon, tz, is_leap,
        )
        let ext_hor = round0(sp.extraterrestrial_hor_w_m2)
        let ext_dir = round0(sp.extraterrestrial_dir_w_m2)

        // Physically consistent clear/partly-cloudy solar split satisfying GHI = DHI + DNI*cos(theta_z)
        let mut dni = 0.0
        let mut dhi = 0.0
        let mut ghi = 0.0
        let mut sky_tenths = 2
        if sp.cos_zenith > 0.02 {
          let am = 1.0 /
            (sp.cos_zenith + 0.15 * @math.pow(sp.altitude_deg + 3.885, -1.253))
          let tau_b = clear_sky_kt * @math.pow(0.76, @math.pow(am, 0.678))
          let cloud_att = 1.0 - 0.35 * cloud_wave
          let raw_dni = sp.extraterrestrial_dir_w_m2 *
            tau_b *
            cloud_att *
            solar_scale
          let raw_dhi = sp.extraterrestrial_hor_w_m2 *
            (0.11 + 0.14 * cloud_wave) *
            solar_scale
          dni = round1(if raw_dni < 0.0 { 0.0 } else { raw_dni })
          dhi = round1(if raw_dhi < 0.0 { 0.0 } else { raw_dhi })
          ghi = round1(dhi + dni * sp.cos_zenith)
          sky_tenths = (cloud_wave * 6.0).floor().to_int()
        } else {
          sky_tenths = (cloud_wave * 5.0).floor().to_int()
        }
        let opq_tenths = if sky_tenths > 1 { sky_tenths - 1 } else { 0 }

        // Horizontal IR radiation from sky emissivity approximation
        let t_k = db + 273.15
        let eps_sky = 0.72 + 0.004 * dp + 0.02 * sky_tenths.to_double()
        let eps_clamped = if eps_sky < 0.55 {
          0.55
        } else if eps_sky > 0.98 {
          0.98
        } else {
          eps_sky
        }
        let hor_ir = round0(eps_clamped * 5.6697e-8 * t_k * t_k * t_k * t_k)

        // Illuminance from luminous efficacy (~105 lm/W global, ~95 direct, ~115 diffuse)
        let glob_illum = round0(ghi * 105.0)
        let dir_illum = round0(dni * 95.0)
        let diff_illum = round0(dhi * 115.0)
        let zen_lum = if ghi > 1.0 { round0(dhi * 18.0) } else { 0.0 }

        // Smooth directional wind field centered on prevailing_dir_deg with diurnal gusting + occasional calms
        let dir_shift = 55.0 *
          @math.sin(
            2.0 * PI * (doy_acc.to_double() * 0.37 + hour.to_double() / 48.0),
          ) +
          35.0 * @math.cos(2.0 * PI * doy_acc.to_double() / 11.0)
        let raw_wd = prevailing_dir_deg + dir_shift
        let norm_wd = (raw_wd % 360.0 + 360.0) % 360.0
        let wd = round0(norm_wd)
        let ws_raw = base_wind_ms +
          1.9 * @math.cos(diurnal_phase) +
          2.1 *
          @math.sin(
            2.0 * PI * doy_acc.to_double() / 3.9 + hour.to_double() * 0.2,
          )
        let ws = if ws_raw < 0.35 { 0.0 } else { round1(ws_raw) }

        let snow_cm = if db < snow_cold_thresh_c { 18.0 } else { 0.0 }
        let days_snow = if snow_cm > 0.0 { 2 } else { 88 }
        let alb = if snow_cm > 0.0 { 0.65 } else { 0.2 }

        records.push({
          year,
          month,
          day,
          hour,
          minute: 60,
          data_source_flags: flags,
          dry_bulb_c: db,
          dew_point_c: dp,
          rel_humidity_pct: rh,
          atmos_pressure_pa: press,
          extraterrestrial_hor_rad: ext_hor,
          extraterrestrial_dir_rad: ext_dir,
          hor_ir_rad: hor_ir,
          ghi_wh_m2: ghi,
          dni_wh_m2: dni,
          dhi_wh_m2: dhi,
          global_illum: glob_illum,
          direct_illum: dir_illum,
          diffuse_illum: diff_illum,
          zenith_lum: zen_lum,
          wind_dir_deg: wd,
          wind_speed_ms: ws,
          total_sky_cover: sky_tenths,
          opaque_sky_cover: opq_tenths,
          visibility_km: 16.0,
          ceiling_height_m: 77777.0,
          present_weather_obs: 9,
          present_weather_codes: "999999999",
          precipitable_water_mm: 14.0,
          aerosol_opt_depth: 0.085,
          snow_depth_cm: snow_cm,
          days_since_snow: days_snow,
          albedo: alb,
          liquid_precip_mm: 0.0,
          liquid_precip_qty_hr: 1.0,
        })
      }
    }
  }

  {
    location: {
      city,
      state_province: state,
      country,
      data_source: "MOONBIT-SYNTH-TMY",
      wmo_number: wmo,
      latitude_deg: lat,
      longitude_deg: lon,
      time_zone_hr: tz,
      elevation_m: elev,
    },
    design_conditions: { count: 0, source_name: "", raw_tokens: [], },
    typical_extreme_periods: {
      periods: [
        {
          name: "Summer - Week Nearest Max Temperature For Period",
          period_type: "Extreme",
          start_date: "7/15",
          end_date: "7/21",
        },
        {
          name: "Winter - Week Nearest Min Temperature For Period",
          period_type: "Extreme",
          start_date: "1/12",
          end_date: "1/18",
        },
      ],
    },
    ground_temperatures: { depths: depths_arr, },
    holidays_dst: {
      leap_year_observed: is_leap,
      dst_start: "0",
      dst_end: "0",
      holidays: [],
    },
    comments_1: comment1,
    comments_2: "Generated deterministically by shirokawa2778/epw clean-room physical climate generator (Apache-2.0)",
    data_periods: {
      records_per_hour: 1,
      periods: [
        {
          name: "Data",
          start_day_of_week: "Monday",
          start_date: "1/1",
          end_date: "12/31",
        },
      ],
    },
    records,
  }
}

///|
/// Built-in 8,760-hour temperate continental climate TMY fixture (40.00°N, -105.25°W, 1,655 m).
pub fn fixture_temperate_tmy() -> EpwDocument {
  build_synthetic_climate(
    "Boulder-Ref", "CO", "USA", "724699", 40.0, -105.25, -7.0, 1655.0, 2023, false,
    11.5, 13.2, 6.8, 11.5, 0.84, 270.0, 3.2, 1.0, -2.0, "Clean-room synthetic temperate continental 8760h TMY climate, exact Spencer/NOAA solar closure",
  )
}

///|
/// Built-in 8,760-hour hot-arid desert climate TMY fixture (33.43°N, -112.02°W, 339 m).
pub fn fixture_hot_arid_tmy() -> EpwDocument {
  build_synthetic_climate(
    "Phoenix-Ref", "AZ", "USA", "722780", 33.43, -112.02, -7.0, 339.0, 2023, false,
    24.2, 11.5, 7.4, 22.0, 0.92, 112.5, 2.6, 1.05, -20.0, "Clean-room synthetic hot-arid desert 8760h TMY climate, high CDD and clear-sky DNI",
  )
}

///|
/// Built-in 8,760-hour cold subarctic climate TMY fixture (64.82°N, -147.87°W, 138 m).
pub fn fixture_cold_subarctic_tmy() -> EpwDocument {
  build_synthetic_climate(
    "Fairbanks-Ref", "AK", "USA", "702610", 64.82, -147.87, -9.0, 138.0, 2023, false,
    -2.4, 18.5, 5.2, 4.5, 0.78, 45.0, 2.6, 0.95, 0.0, "Clean-room synthetic cold subarctic 8760h TMY climate, extreme HDD and high-latitude photoperiod",
  )
}

///|
/// Built-in 8,760-hour future warming scenario (+2.5 °C mean shift, +3% solar) paired with `fixture_temperate_tmy`.
pub fn fixture_temperate_future_2050() -> EpwDocument {
  build_synthetic_climate(
    "Boulder-Ref-2050", "CO", "USA", "724699", 40.0, -105.25, -7.0, 1655.0, 2050,
    false, 14.0, 13.4, 7.0, 11.8, 0.84, 270.0, 3.3, 1.03, -2.0, "Clean-room synthetic 2050 warming scenario (+2.5 C mean dry-bulb, +3% irradiance) for diff gating",
  )
}

///|
/// Built-in 8,784-hour full leap-year climate fixture (`LeapYearObserved=Yes`, including Feb 29).
pub fn fixture_temperate_leap_8784() -> EpwDocument {
  build_synthetic_climate(
    "Boulder-Leap-2024", "CO", "USA", "724699", 40.0, -105.25, -7.0, 1655.0, 2024,
    true, 11.5, 13.2, 6.8, 11.5, 0.84, 270.0, 3.2, 1.0, -2.0, "Clean-room synthetic 8784h leap-year EPW climate (LeapYearObserved=Yes, Feb 29 included)",
  )
}

///|
/// Built-in intentionally defective 8,760-hour EPW fixture containing daytime solar-closure corruption,
/// nighttime positive irradiance, dew-point > dry-bulb inversion, wind bounds violation, and missing burst.
pub fn fixture_defective_audit() -> EpwDocument {
  let base = fixture_temperate_tmy()
  let recs : Array[EpwRecord] = Array(capacity=base.records.length())
  for i in 0..<base.records.length() {
    let r = base.records[i]
    if i == 12 {
      // Noon Jan 1: corrupt daytime GHI by +250 Wh/m^2 (breaks solar closure)
      recs.push({ ..r, ghi_wh_m2: r.ghi_wh_m2 + 250.0, })
    } else if i == 2 {
      // 02:00 AM Jan 1: inject nighttime positive GHI (impossible when sun below horizon)
      recs.push({ ..r, ghi_wh_m2: 120.0, dhi_wh_m2: 120.0, })
    } else if i == 240 {
      // Dew-point exceeds dry-bulb by +4.0 C & inconsistent RH
      recs.push({
        ..r,
        dew_point_c: r.dry_bulb_c + 4.0,
        rel_humidity_pct: 55.0,
      })
    } else if i == 500 {
      // Out-of-range wind direction (> 360 deg)
      recs.push({ ..r, wind_dir_deg: 425.0, })
    } else if i >= 1000 && i < 1500 {
      // 500-hour missing dry-bulb burst (>5% missing rate)
      recs.push({ ..r, dry_bulb_c: EPW_MISSING_TEMP_C, })
    } else {
      recs.push(r)
    }
  }
  {
    ..base,
    location: { ..base.location, city: "Defective-QC-Station", },
    comments_1: "Intentionally corrupted EPW fixture for fail-closed QC audit verification",
    records: recs,
  }
}

///|
/// Built-in 8,760-hour Southern Hemisphere temperate coastal climate TMY fixture (Sydney -33.87°S, +151.21°E, TZ +10).
pub fn fixture_southern_temperate_tmy() -> EpwDocument {
  build_synthetic_climate(
    "Sydney-Ref", "NSW", "AUS", "947670", -33.87, 151.21, 10.0, 19.0, 2023, false,
    18.0, 5.8, 4.6, 5.2, 0.80, 157.5, 3.8, 1.0, -5.0, "Clean-room synthetic Southern Hemisphere 8760h TMY climate (austral summer in Jan, exact solar closure)",
  )
}

///|
/// Built-in 8,760-hour high-latitude Arctic polar climate TMY fixture (Tromso +69.65°N, +18.96°E, TZ +1)
/// exercising both midnight-sun polar day (24/24 sunlit hours in June) and polar night (0/24 sunlit hours in Dec).
pub fn fixture_arctic_polar_tmy() -> EpwDocument {
  build_synthetic_climate(
    "Tromso-Ref", "NO", "NOR", "010260", 69.65, 18.96, 1.0, 100.0, 2023, false, 2.8,
    9.2, 2.8, 3.2, 0.74, 202.5, 4.1, 0.92, -1.0, "Clean-room synthetic Arctic polar 8760h TMY climate with polar day and polar night solar extremes",
  )
}

///|
/// Dispatch built-in climate fixtures by canonical name.
pub fn generate_fixture_epw(name : String) -> Result[EpwDocument, EpwError] {
  match name {
    "temperate_tmy" => Ok(fixture_temperate_tmy())
    "hot_arid_tmy" => Ok(fixture_hot_arid_tmy())
    "cold_subarctic_tmy" => Ok(fixture_cold_subarctic_tmy())
    "temperate_future_2050" => Ok(fixture_temperate_future_2050())
    "temperate_leap_8784" => Ok(fixture_temperate_leap_8784())
    "southern_temperate_tmy" => Ok(fixture_southern_temperate_tmy())
    "arctic_polar_tmy" => Ok(fixture_arctic_polar_tmy())
    "defective_audit" => Ok(fixture_defective_audit())
    _ => Err(UnknownFixture(name))
  }
}
