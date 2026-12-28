///|
fn main {
  let doc = @epw.fixture_temperate_tmy()
  let epw_text = @epw.serialize_epw(doc)
  match @epw.parse_epw(epw_text) {
    Err(e) => println("ERROR parse_epw: " + ToJson::to_json(e).stringify())
    Ok(parsed) => {
      let summary = @epw.compute_solar_summary(parsed)
      let dd = @epw.compute_hdd_cdd(parsed, hdd_base_c=18.0, cdd_base_c=18.0)
      let comfort = @epw.compute_thermal_comfort(parsed)
      let cert = @epw.audit_epw(parsed)
      let design_str = match @epw.compute_design_days(parsed) {
        Ok(d) =>
          "0.4% cool=" +
          d.cooling_04_db_c.to_string() +
          "C (MCWB=" +
          d.cooling_04_mcwb_c.to_string() +
          "C), 99.6% heat=" +
          d.heating_996_db_c.to_string() +
          "C"
        Err(e) => "ERROR: " + ToJson::to_json(e).stringify()
      }
      let wind_str = match @epw.compute_wind_rose(parsed) {
        Ok(w) =>
          "prevailing=" +
          w.prevailing_sector +
          ", mean=" +
          w.overall_mean_speed_ms.to_string() +
          "m/s, calm=" +
          w.calm_pct.to_string() +
          "%"
        Err(e) => "ERROR: " + ToJson::to_json(e).stringify()
      }
      println("Station: " + parsed.station_label())
      println("Records: " + parsed.records.length().to_string())
      println(
        "Annual Mean DB: " +
        summary.annual_mean_db_c.to_string() +
        " C | GHI: " +
        summary.annual_ghi_kwh_m2.to_string() +
        " kWh/m2 | Peak Sun: " +
        summary.daily_peak_sun_hours.to_string() +
        " h/d",
      )
      println(
        "Degree-Days (18C): HDD_hr=" +
        dd.annual_hdd_hourly.to_string() +
        ", CDD_hr=" +
        dd.annual_cdd_hourly.to_string(),
      )
      println("ASHRAE Design Days: " + design_str)
      println("Wind Rose: " + wind_str)
      println(
        "ASHRAE 55 Adaptive 80%: " +
        comfort.adaptive_80_hours.to_string() +
        " h (" +
        comfort.adaptive_80_pct.to_string() +
        "%)",
      )
      println(
        "Audit Certified: " +
        cert.certified.to_string() +
        " | Closure RMSE: " +
        cert.solar_closure_rmse_wh_m2.to_string() +
        " Wh/m2 | SHA-256: " +
        cert.canonical_sha256_hex,
      )
    }
  }
}
