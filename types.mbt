///|
/// Mathematical constant `pi`.
pub const PI : Double = @math.PI

///|
/// Degrees-to-radians conversion factor (`pi / 180`).
pub const DEG_TO_RAD : Double = 0.017453292519943295

///|
/// Radians-to-degrees conversion factor (`180 / pi`).
pub const RAD_TO_DEG : Double = 57.29577951308232

///|
/// Standard solar constant `I_sc` in W/m² (WMO / EnergyPlus reference).
pub const SOLAR_CONSTANT_W_M2 : Double = 1366.1

///|
/// Normative DOE EnergyPlus Weather (`.epw`) missing-value sentinels per Weather Data Dictionary.
pub const EPW_MISSING_TEMP_C : Double = 99.9

///|
pub const EPW_MISSING_RH_PCT : Double = 999.0

///|
pub const EPW_MISSING_PRESSURE_PA : Double = 999999.0

///|
pub const EPW_MISSING_RAD_WH_M2 : Double = 9999.0

///|
pub const EPW_MISSING_ILLUM_LUX : Double = 999999.0

///|
pub const EPW_MISSING_ZENITH_LUM : Double = 9999.0

///|
pub const EPW_MISSING_WIND_DIR_DEG : Double = 999.0

///|
pub const EPW_MISSING_WIND_SPEED_MS : Double = 999.0

///|
pub const EPW_MISSING_SKY_COVER : Int32 = 99

///|
pub const EPW_MISSING_VISIBILITY_KM : Double = 9999.0

///|
pub const EPW_MISSING_CEILING_M : Double = 99999.0

///|
pub const EPW_MISSING_PW_MM : Double = 999.0

///|
pub const EPW_MISSING_AOD : Double = 0.999

///|
pub const EPW_MISSING_SNOW_DEPTH_CM : Double = 999.0

///|
pub const EPW_MISSING_DAYS_SINCE_SNOW : Int32 = 99

///|
pub const EPW_MISSING_ALBEDO : Double = 999.0

///|
pub const EPW_MISSING_LIQUID_PRECIP_MM : Double = 999.0

///|
pub const EPW_MISSING_LIQUID_PRECIP_HR : Double = 99.0

///|
/// Return true when a dry-bulb or dew-point value matches the EnergyPlus missing sentinel (`99.9` or `>= 99.85`).
pub fn is_missing_temp(val : Double) -> Bool {
  (val - EPW_MISSING_TEMP_C).abs() < 0.05 || val >= 99.85
}

///|
/// Return true when a relative humidity value matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_rh(val : Double) -> Bool {
  (val - EPW_MISSING_RH_PCT).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when an atmospheric pressure value matches the EnergyPlus missing sentinel (`999999`).
pub fn is_missing_pressure(val : Double) -> Bool {
  (val - EPW_MISSING_PRESSURE_PA).abs() < 0.5 || val >= 999998.5
}

///|
/// Return true when a solar/infrared radiation field matches the EnergyPlus missing sentinel (`9999`).
pub fn is_missing_rad(val : Double) -> Bool {
  (val - EPW_MISSING_RAD_WH_M2).abs() < 0.5 || val >= 9998.5
}

///|
/// Return true when an illuminance field matches the EnergyPlus missing sentinel (`999999`).
pub fn is_missing_illum(val : Double) -> Bool {
  (val - EPW_MISSING_ILLUM_LUX).abs() < 0.5 || val >= 999998.5
}

///|
/// Return true when zenith luminance matches the EnergyPlus missing sentinel (`9999`).
pub fn is_missing_zenith_lum(val : Double) -> Bool {
  (val - EPW_MISSING_ZENITH_LUM).abs() < 0.5 || val >= 9998.5
}

///|
/// Return true when wind direction matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_wind_dir(val : Double) -> Bool {
  (val - EPW_MISSING_WIND_DIR_DEG).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when wind speed matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_wind_speed(val : Double) -> Bool {
  (val - EPW_MISSING_WIND_SPEED_MS).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when sky cover matches the EnergyPlus missing sentinel (`99`).
pub fn is_missing_sky_cover(val : Int32) -> Bool {
  val == EPW_MISSING_SKY_COVER
}

///|
/// Return true when visibility matches the EnergyPlus missing sentinel (`9999`).
pub fn is_missing_visibility(val : Double) -> Bool {
  (val - EPW_MISSING_VISIBILITY_KM).abs() < 0.5 || val >= 9998.5
}

///|
/// Return true when ceiling height matches the EnergyPlus missing sentinel (`99999`).
pub fn is_missing_ceiling(val : Double) -> Bool {
  (val - EPW_MISSING_CEILING_M).abs() < 0.5 || val >= 99998.5
}

///|
/// Return true when precipitable water matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_pw(val : Double) -> Bool {
  (val - EPW_MISSING_PW_MM).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when aerosol optical depth matches the EnergyPlus missing sentinel (`0.999`).
pub fn is_missing_aod(val : Double) -> Bool {
  (val - EPW_MISSING_AOD).abs() < 0.0005 || val >= 0.9985
}

///|
/// Return true when snow depth matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_snow_depth(val : Double) -> Bool {
  (val - EPW_MISSING_SNOW_DEPTH_CM).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when days since last snowfall matches the EnergyPlus missing sentinel (`99`).
pub fn is_missing_days_since_snow(val : Int32) -> Bool {
  val == EPW_MISSING_DAYS_SINCE_SNOW
}

///|
/// Return true when albedo matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_albedo(val : Double) -> Bool {
  (val - EPW_MISSING_ALBEDO).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when liquid precipitation depth matches the EnergyPlus missing sentinel (`999`).
pub fn is_missing_liquid_precip(val : Double) -> Bool {
  (val - EPW_MISSING_LIQUID_PRECIP_MM).abs() < 0.5 || val >= 998.5
}

///|
/// Return true when liquid precipitation quantity matches the EnergyPlus missing sentinel (`99`).
pub fn is_missing_liquid_precip_hr(val : Double) -> Bool {
  (val - EPW_MISSING_LIQUID_PRECIP_HR).abs() < 0.5 || val >= 98.5
}

///|
/// Temperature unit selection for degree-day and physical unit-invariance checks.
#derive(Debug, Eq, ToJson)
pub(all) enum TempUnit {
  /// Degrees Celsius (`°C`, normative EnergyPlus `.epw` internal scale).
  Celsius
  /// Degrees Fahrenheit (`°F`, exact `T_F = T_C * 1.8 + 32.0`, `ΔT_F = 1.8 * ΔT_C`).
  Fahrenheit
}

///|
/// Structured fail-closed error diagnostics with 1-based line numbers.
#derive(Debug, Eq, ToJson)
pub(all) enum EpwError {
  /// Input string was empty or whitespace-only.
  EmptyInput
  /// Invalid UTF-8 or UTF-16 byte stream encoding.
  InvalidEncoding(String)
  /// Missing or malformed normative EPW header line (`line, expected_header, detail`).
  MalformedHeader(Int32, String, String)
  /// Insufficient comma-separated columns on a line (`line, expected_min, actual`).
  InvalidFieldCount(Int32, Int32, Int32)
  /// Corrupt or non-finite numeric token (`line, field_name, token`).
  InvalidNumber(Int32, String, String)
  /// Geographic coordinate, timezone, or elevation outside valid Earth bounds (`line, field_name, value`).
  InvalidCoordinate(Int32, String, Double)
  /// Invalid calendar date or hour/minute field (`line, year, month, day, hour`).
  InvalidDate(Int32, Int32, Int32, Int32, Int32)
  /// Invalid analytical configuration or runtime parameter.
  InvalidParameter(String)
  /// Requested built-in fixture name does not exist.
  UnknownFixture(String)
}

///|
/// EPW Header Line 1: `LOCATION`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwLocation {
  city : String
  state_province : String
  country : String
  data_source : String
  wmo_number : String
  latitude_deg : Double
  longitude_deg : Double
  time_zone_hr : Double
  elevation_m : Double
}

///|
/// EPW Header Line 2: `DESIGN CONDITIONS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwDesignConditions {
  count : Int32
  source_name : String
  raw_tokens : Array[String]
}

///|
/// Single entry inside EPW Header Line 3: `TYPICAL/EXTREME PERIODS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwTypicalExtremePeriod {
  name : String
  period_type : String
  start_date : String
  end_date : String
}

///|
/// EPW Header Line 3: `TYPICAL/EXTREME PERIODS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwTypicalExtremePeriods {
  periods : Array[EpwTypicalExtremePeriod]
}

///|
/// Single soil-depth profile inside EPW Header Line 4: `GROUND TEMPERATURES`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwGroundTemperatureDepth {
  depth_m : Double
  conductivity_w_mk : Double?
  density_kg_m3 : Double?
  specific_heat_j_kgk : Double?
  /// Exactly 12 monthly undisturbed ground temperatures (`°C`, Jan..Dec).
  monthly_temp_c : Array[Double]
}

///|
/// EPW Header Line 4: `GROUND TEMPERATURES`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwGroundTemperatures {
  depths : Array[EpwGroundTemperatureDepth]
}

///|
/// Single holiday entry inside EPW Header Line 5: `HOLIDAYS/DAYLIGHT SAVINGS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwHoliday {
  name : String
  date_spec : String
}

///|
/// EPW Header Line 5: `HOLIDAYS/DAYLIGHT SAVINGS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwHolidaysDaylightSavings {
  leap_year_observed : Bool
  dst_start : String
  dst_end : String
  holidays : Array[EpwHoliday]
}

///|
/// Single period descriptor inside EPW Header Line 8: `DATA PERIODS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwDataPeriod {
  name : String
  start_day_of_week : String
  start_date : String
  end_date : String
}

///|
/// EPW Header Line 8: `DATA PERIODS`.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwDataPeriods {
  records_per_hour : Int32
  periods : Array[EpwDataPeriod]
}

///|
/// Complete 35-column hourly weather record per U.S. DOE EnergyPlus `.epw` Weather Data Dictionary.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwRecord {
  /// Col 1: Year (e.g. 1998, 2005, 2024).
  year : Int32
  /// Col 2: Month (`1..12`).
  month : Int32
  /// Col 3: Day of month (`1..31`).
  day : Int32
  /// Col 4: Hour (`1..24`, EPW convention where hour 1 covers 00:00–01:00).
  hour : Int32
  /// Col 5: Minute (`0..60`, typically `60` or `0` for hourly records).
  minute : Int32
  /// Col 6: Data Source and Uncertainty Flags (44-character or custom DOE code string).
  data_source_flags : String
  /// Col 7: Dry Bulb Temperature (`°C`, missing = `99.9`).
  dry_bulb_c : Double
  /// Col 8: Dew Point Temperature (`°C`, missing = `99.9`).
  dew_point_c : Double
  /// Col 9: Relative Humidity (`%`, `0..100`, missing = `999`).
  rel_humidity_pct : Double
  /// Col 10: Atmospheric Station Pressure (`Pa`, missing = `999999`).
  atmos_pressure_pa : Double
  /// Col 11: Extraterrestrial Horizontal Radiation (`Wh/m²`, missing = `9999`).
  extraterrestrial_hor_rad : Double
  /// Col 12: Extraterrestrial Direct Normal Radiation (`Wh/m²`, missing = `9999`).
  extraterrestrial_dir_rad : Double
  /// Col 13: Horizontal Infrared Radiation Intensity (`Wh/m²`, missing = `9999`).
  hor_ir_rad : Double
  /// Col 14: Global Horizontal Radiation — GHI (`Wh/m²`, missing = `9999`).
  ghi_wh_m2 : Double
  /// Col 15: Direct Normal Radiation — DNI (`Wh/m²`, missing = `9999`).
  dni_wh_m2 : Double
  /// Col 16: Diffuse Horizontal Radiation — DHI (`Wh/m²`, missing = `9999`).
  dhi_wh_m2 : Double
  /// Col 17: Global Horizontal Illuminance (`lux`, missing = `999999`).
  global_illum : Double
  /// Col 18: Direct Normal Illuminance (`lux`, missing = `999999`).
  direct_illum : Double
  /// Col 19: Diffuse Horizontal Illuminance (`lux`, missing = `999999`).
  diffuse_illum : Double
  /// Col 20: Zenith Luminance (`Cd/m²`, missing = `9999`).
  zenith_lum : Double
  /// Col 21: Wind Direction (`deg`, `0..360`, missing = `999`).
  wind_dir_deg : Double
  /// Col 22: Wind Speed (`m/s`, `>= 0`, missing = `999`).
  wind_speed_ms : Double
  /// Col 23: Total Sky Cover (tenths `0..10`, missing = `99`).
  total_sky_cover : Int32
  /// Col 24: Opaque Sky Cover (tenths `0..10`, missing = `99`).
  opaque_sky_cover : Int32
  /// Col 25: Visibility (`km`, missing = `9999`).
  visibility_km : Double
  /// Col 26: Ceiling Height (`m`, missing = `99999`).
  ceiling_height_m : Double
  /// Col 27: Present Weather Observation (`0`=observed, `9`=missing).
  present_weather_obs : Int32
  /// Col 28: Present Weather Codes (9-digit WMO code string).
  present_weather_codes : String
  /// Col 29: Precipitable Water (`mm`, missing = `999`).
  precipitable_water_mm : Double
  /// Col 30: Aerosol Optical Depth (thousandths / unitless, missing = `0.999`).
  aerosol_opt_depth : Double
  /// Col 31: Snow Depth (`cm`, missing = `999`).
  snow_depth_cm : Double
  /// Col 32: Days Since Last Snowfall (`days`, missing = `99`).
  days_since_snow : Int32
  /// Col 33: Albedo (unitless, missing = `999`).
  albedo : Double
  /// Col 34: Liquid Precipitation Depth (`mm`, missing = `999`).
  liquid_precip_mm : Double
  /// Col 35: Liquid Precipitation Quantity (`hr`, missing = `99`).
  liquid_precip_qty_hr : Double
}

///|
/// Complete lossless representation of a U.S. DOE EnergyPlus Weather (`.epw`) file.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwDocument {
  location : EpwLocation
  design_conditions : EpwDesignConditions
  typical_extreme_periods : EpwTypicalExtremePeriods
  ground_temperatures : EpwGroundTemperatures
  holidays_dst : EpwHolidaysDaylightSavings
  comments_1 : String
  comments_2 : String
  data_periods : EpwDataPeriods
  records : Array[EpwRecord]
}

///|
/// Return a human-readable station label (`City, State, Country (WMO ...)`).
pub fn EpwDocument::station_label(self : EpwDocument) -> String {
  let loc = self.location
  let sb = StringBuilder(capacity=64)
  sb.write_string(loc.city)
  if loc.state_province.length() > 0 {
    sb.write_string(", ")
    sb.write_string(loc.state_province)
  }
  if loc.country.length() > 0 {
    sb.write_string(", ")
    sb.write_string(loc.country)
  }
  if loc.wmo_number.length() > 0 {
    sb.write_string(" (WMO ")
    sb.write_string(loc.wmo_number)
    sb.write_string(")")
  }
  sb.to_string()
}

///|
/// Solar geometry position computed from Spencer (1971) / NOAA equations (including ENU azimuth `[0, 360)`).
#derive(Debug, Eq, ToJson)
pub(all) struct SolarPosition {
  day_of_year : Int32
  local_hour : Double
  declination_rad : Double
  equation_of_time_min : Double
  hour_angle_rad : Double
  cos_zenith : Double
  zenith_deg : Double
  altitude_deg : Double
  /// Solar azimuth angle in degrees clockwise from true North (`0=N, 90=E, 180=S, 270=W`).
  azimuth_deg : Double
  extraterrestrial_dir_w_m2 : Double
  extraterrestrial_hor_w_m2 : Double
}

///|
/// Sky-diffuse transposition model for tilted Plane-of-Array (POA) solar irradiance.
#derive(Debug, Eq, ToJson)
pub(all) enum PoaModel {
  /// Liu & Jordan (1960) isotropic sky-diffuse transposition model.
  Isotropic
  /// Hay & Davies (1980) anisotropic circumsolar + isotropic sky-diffuse model.
  HayDavies
}

///|
/// Hourly tilted Plane-of-Array (POA) solar irradiance decomposition (`Wh/m²`).
#derive(Debug, Eq, ToJson)
pub(all) struct PoaIrradiance {
  aoi_deg : Double
  cos_aoi : Double
  poa_beam_wh_m2 : Double
  poa_sky_diffuse_wh_m2 : Double
  poa_ground_diffuse_wh_m2 : Double
  poa_total_wh_m2 : Double
}

///|
/// Monthly tilted Plane-of-Array (POA) solar irradiation breakdown (`kWh/m²`).
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyTiltedSolar {
  month : Int32
  record_count : Int32
  ghi_kwh_m2 : Double
  poa_total_kwh_m2 : Double
  poa_beam_kwh_m2 : Double
  poa_diffuse_kwh_m2 : Double
  poa_ground_kwh_m2 : Double
  max_poa_wh_m2 : Double
}

///|
/// Annual & monthly tilted-surface Plane-of-Array (POA) irradiance summary for PV & building facades.
#derive(Debug, Eq, ToJson)
pub(all) struct TiltedSolarReport {
  tilt_deg : Double
  surface_azimuth_deg : Double
  default_albedo : Double
  model : PoaModel
  record_count : Int32
  annual_ghi_kwh_m2 : Double
  annual_poa_total_kwh_m2 : Double
  annual_poa_beam_kwh_m2 : Double
  annual_poa_diffuse_kwh_m2 : Double
  annual_poa_ground_kwh_m2 : Double
  poa_peak_sun_hours : Double
  max_poa_wh_m2 : Double
  transposition_gain_pct : Double
  monthly : Array[MonthlyTiltedSolar]
}

///|
/// Monthly air-density-corrected wind power density summary.
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyWindPower {
  month : Int32
  valid_hours : Int32
  mean_air_density_kg_m3 : Double
  mean_wind_speed_ms : Double
  mean_wind_power_density_w_m2 : Double
  wind_energy_kwh_m2 : Double
}

///|
/// Annual & monthly moist-air-density-corrected wind power density report (`0.5 * rho * v^3`).
#derive(Debug, Eq, ToJson)
pub(all) struct WindPowerReport {
  valid_hours : Int32
  mean_air_density_kg_m3 : Double
  mean_wind_speed_ms : Double
  mean_wind_power_density_w_m2 : Double
  max_wind_power_density_w_m2 : Double
  annual_wind_energy_kwh_m2 : Double
  /// DOE/NREL 10 m reference wind power class (`1..7`).
  nrel_wind_class : Int32
  monthly : Array[MonthlyWindPower]
}

///|
/// Psychrometric state evaluated from dry-bulb, dew-point/RH, and barometric pressure.
#derive(Debug, Eq, ToJson)
pub(all) struct PsychroState {
  dry_bulb_c : Double
  dew_point_c : Double
  wet_bulb_c : Double
  rel_humidity_pct : Double
  sat_vapor_pressure_pa : Double
  vapor_pressure_pa : Double
  humidity_ratio_kg_kg : Double
  enthalpy_kj_kg : Double
  specific_volume_m3_kg : Double
  air_density_kg_m3 : Double
}

///|
/// Configurable physical quality-control thresholds for `audit_epw`.
#derive(Debug, Eq, ToJson)
pub(all) struct AuditConfig {
  /// Maximum tolerated missing-value rate per core weather variable (`%`, default `5.0`).
  max_missing_rate_pct : Double
  /// Maximum daytime solar closure RMSE `|GHI - (DHI + DNI*cos(theta_z))|` (`Wh/m²`, default `25.0`).
  max_solar_closure_rmse_wh_m2 : Double
  /// Maximum single-hour daytime solar closure error (`Wh/m²`, default `120.0`).
  max_solar_closure_max_err_wh_m2 : Double
  /// Maximum tolerated nighttime solar irradiance when sun is below horizon (`Wh/m²`, default `15.0`).
  max_night_rad_wh_m2 : Double
  /// Maximum physically permitted daytime clearness index `k_t = GHI / ETR_h` (default `1.2`).
  max_clearness_index_kt : Double
  /// Maximum tolerated `dew_point - dry_bulb` overshoot (`°C`, default `0.5`).
  dew_point_tolerance_c : Double
  /// Maximum tolerated Magnus-Tetens RH discrepancy (`%`, default `10.0`).
  max_rh_discrepancy_pct : Double
  /// Maximum relative pressure deviation from ISA barometric standard (`0..1`, default `0.15`).
  max_pressure_rel_dev : Double
  /// Whether to require full chronological annual coverage (`8760` or `8784` hourly records).
  require_full_year : Bool
}

///|
/// Default normative physical QC audit thresholds.
pub fn AuditConfig::default() -> AuditConfig {
  {
    max_missing_rate_pct: 5.0,
    max_solar_closure_rmse_wh_m2: 25.0,
    max_solar_closure_max_err_wh_m2: 120.0,
    max_night_rad_wh_m2: 15.0,
    max_clearness_index_kt: 1.2,
    dew_point_tolerance_c: 0.5,
    max_rh_discrepancy_pct: 10.0,
    max_pressure_rel_dev: 0.15,
    require_full_year: true,
  }
}

///|
/// Independent physical solar-closure, chronological, and psychrometric audit certificate.
#derive(Debug, Eq, ToJson)
pub(all) struct EpwAuditCertificate {
  certified : Bool
  station_label : String
  record_count : Int32
  expected_record_count : Int32
  records_per_hour : Int32
  leap_year_observed : Bool
  chronological_ok : Bool
  chronological_breaks : Int32
  full_year_coverage : Bool
  missing_dry_bulb_count : Int32
  missing_dew_point_count : Int32
  missing_rh_count : Int32
  missing_pressure_count : Int32
  missing_ghi_count : Int32
  missing_dni_count : Int32
  missing_dhi_count : Int32
  missing_wind_dir_count : Int32
  missing_wind_speed_count : Int32
  max_missing_rate_pct : Double
  daytime_solar_hours : Int32
  solar_closure_rmse_wh_m2 : Double
  solar_closure_max_err_wh_m2 : Double
  max_clearness_index_kt : Double
  clearness_index_violations : Int32
  nighttime_rad_violations : Int32
  negative_radiation_violations : Int32
  dew_point_exceeds_dry_bulb_count : Int32
  rh_out_of_range_count : Int32
  rh_magnus_rmse_pct : Double
  rh_magnus_violations : Int32
  wind_violations : Int32
  pressure_sanity_violations : Int32
  temp_unit_invariance_err : Double
  canonical_sha256_hex : String
  issues : Array[String]
}

///|
/// Monthly Heating & Cooling Degree Days (`HDD`/`CDD`) and Degree Hours (`HDH`/`CDH`) breakdown.
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyDegreeDays {
  month : Int32
  days_count : Int32
  valid_hours : Int32
  hdd_hourly : Double
  cdd_hourly : Double
  hdh : Double
  cdh : Double
  hdd_daily_mean : Double
  cdd_daily_mean : Double
}

///|
/// Annual & monthly Heating/Cooling Degree Days and Degree Hours report (in `Celsius` or `Fahrenheit`).
#derive(Debug, Eq, ToJson)
pub(all) struct DegreeDaysReport {
  unit : TempUnit
  hdd_base : Double
  cdd_base : Double
  annual_hdd_hourly : Double
  annual_cdd_hourly : Double
  annual_hdh : Double
  annual_cdh : Double
  annual_hdd_daily_mean : Double
  annual_cdd_daily_mean : Double
  monthly : Array[MonthlyDegreeDays]
}

///|
/// Monthly enthalpy-based sensible and latent cooling load hours breakdown.
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyEnthalpyLoad {
  month : Int32
  valid_hours : Double
  enthalpy_cooling_hours : Double
  sensible_cooling_hours : Double
  latent_cooling_hours : Double
  simultaneous_sensible_latent_hours : Double
  sensible_only_hours : Double
  latent_only_hours : Double
  economizer_hours : Double
  cooling_enthalpy_kj_hr_kg : Double
  sensible_cooling_kj_hr_kg : Double
  latent_cooling_kj_hr_kg : Double
}

///|
/// Annual & monthly ASHRAE enthalpy-based sensible/latent cooling load hours and outdoor-air energy indices.
#derive(Debug, Eq, ToJson)
pub(all) struct EnthalpyLoadReport {
  sensible_base_c : Double
  latent_w_base_kg_kg : Double
  enthalpy_base_kj_kg : Double
  valid_hours : Double
  enthalpy_cooling_hours : Double
  sensible_cooling_hours : Double
  latent_cooling_hours : Double
  simultaneous_sensible_latent_hours : Double
  sensible_only_hours : Double
  latent_only_hours : Double
  economizer_hours : Double
  cooling_enthalpy_kj_hr_kg : Double
  sensible_cooling_kj_hr_kg : Double
  latent_cooling_kj_hr_kg : Double
  mean_annual_enthalpy_kj_kg : Double
  max_annual_enthalpy_kj_kg : Double
  monthly : Array[MonthlyEnthalpyLoad]
}

///|
/// ASHRAE climatic design conditions (empirical quantiles + mean coincident wet-bulb).
#derive(Debug, Eq, ToJson)
pub(all) struct DesignDaysReport {
  valid_hours : Int32
  cooling_04_db_c : Double
  cooling_04_mcwb_c : Double
  cooling_04_enthalpy_kj_kg : Double
  cooling_10_db_c : Double
  cooling_10_mcwb_c : Double
  cooling_10_enthalpy_kj_kg : Double
  cooling_20_db_c : Double
  cooling_20_mcwb_c : Double
  heating_990_db_c : Double
  heating_996_db_c : Double
  extreme_max_db_c : Double
  extreme_min_db_c : Double
  annual_mean_db_c : Double
  annual_mean_wb_c : Double
  annual_max_dp_c : Double
  mean_diurnal_range_c : Double
}

///|
/// Monthly temperature, humidity, and solar irradiation summary.
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyClimateSummary {
  month : Int32
  record_count : Int32
  mean_db_c : Double
  min_db_c : Double
  max_db_c : Double
  mean_rh_pct : Double
  mean_wind_ms : Double
  ghi_kwh_m2 : Double
  dni_kwh_m2 : Double
  dhi_kwh_m2 : Double
  max_ghi_wh_m2 : Double
  max_dni_wh_m2 : Double
}

///|
/// Annual & monthly climate and solar irradiation summary.
#derive(Debug, Eq, ToJson)
pub(all) struct ClimateSummary {
  station_label : String
  record_count : Int32
  annual_mean_db_c : Double
  annual_min_db_c : Double
  annual_max_db_c : Double
  annual_mean_rh_pct : Double
  annual_mean_wind_ms : Double
  annual_ghi_kwh_m2 : Double
  annual_dni_kwh_m2 : Double
  annual_dhi_kwh_m2 : Double
  daily_peak_sun_hours : Double
  max_ghi_wh_m2 : Double
  max_dni_wh_m2 : Double
  monthly : Array[MonthlyClimateSummary]
}

///|
/// Single 22.5° compass sector inside the 16-sector Wind Rose.
#derive(Debug, Eq, ToJson)
pub(all) struct WindRoseSector {
  label : String
  center_deg : Double
  count : Int32
  frequency_pct : Double
  mean_speed_ms : Double
  max_speed_ms : Double
  /// Speed class counts: `[0.5..3), [3..6), [6..10), >=10` m/s.
  bin_light_count : Int32
  bin_moderate_count : Int32
  bin_fresh_count : Int32
  bin_strong_count : Int32
}

///|
/// Full 16-sector Wind Rose distribution report.
#derive(Debug, Eq, ToJson)
pub(all) struct WindRoseReport {
  calm_threshold_ms : Double
  valid_hours : Int32
  calm_count : Int32
  calm_pct : Double
  overall_mean_speed_ms : Double
  overall_max_speed_ms : Double
  prevailing_sector : String
  sectors : Array[WindRoseSector]
}

///|
/// Monthly ASHRAE 55-2020 adaptive thermal comfort band summary.
#derive(Debug, Eq, ToJson)
pub(all) struct MonthlyAdaptiveComfort {
  month : Int32
  prevailing_mean_out_c : Double
  applicable : Bool
  neutral_temp_c : Double
  low_80_c : Double
  high_80_c : Double
  low_90_c : Double
  high_90_c : Double
  hours_in_80 : Int32
  hours_in_90 : Int32
  valid_hours : Int32
}

///|
/// ASHRAE 55-2020 adaptive thermal comfort & mutually-exclusive 6-zone bioclimatic report.
#derive(Debug, Eq, ToJson)
pub(all) struct ThermalComfortReport {
  valid_hours : Int32
  adaptive_applicable_hours : Int32
  adaptive_80_hours : Int32
  adaptive_80_pct : Double
  adaptive_90_hours : Int32
  adaptive_90_pct : Double
  /// Mutually-exclusive 6-zone bioclimatic partition summing strictly to `valid_hours`.
  comfort_static_hours : Int32
  natural_ventilation_hours : Int32
  dehumidification_hours : Int32
  active_cooling_hours : Int32
  passive_solar_heating_hours : Int32
  active_heating_hours : Int32
  monthly : Array[MonthlyAdaptiveComfort]
}

///|
/// Climate snapshot `diff` gate comparing two `.epw` files (TMY vs AMY, baseline vs future, or round-trip).
#derive(Debug, Eq, ToJson)
pub(all) struct EpwDiffReport {
  station_a : String
  station_b : String
  record_count_a : Int32
  record_count_b : Int32
  mean_temp_delta_c : Double
  max_abs_temp_diff_c : Double
  hdd_hourly_delta : Double
  cdd_hourly_delta : Double
  annual_ghi_delta_kwh_m2 : Double
  annual_ghi_rel_diff : Double
  cooling_04_delta_c : Double
  heating_996_delta_c : Double
  comfort_80_hours_delta : Int32
  within_tolerance : Bool
  violations : Array[String]
}
