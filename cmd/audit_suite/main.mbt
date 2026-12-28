///|
fn emit_fixture_audit(name : String) -> Unit {
  match @epw.generate_fixture_epw(name) {
    Err(e) => {
      let err_json : Json = {
        "fixture": ToJson::to_json(name),
        "ok": ToJson::to_json(false),
        "error": ToJson::to_json(e),
      }
      println(err_json.stringify())
    }
    Ok(raw_doc) => {
      let serialized = @epw.serialize_epw(raw_doc)
      match @epw.parse_epw(serialized) {
        Err(e) => {
          let err_json : Json = {
            "fixture": ToJson::to_json(name),
            "ok": ToJson::to_json(false),
            "error": ToJson::to_json(e),
          }
          println(err_json.stringify())
        }
        Ok(doc) => {
          let summary = @epw.compute_solar_summary(doc)
          let dd = @epw.compute_hdd_cdd(doc, hdd_base_c=18.0, cdd_base_c=18.0)
          let enth = @epw.compute_enthalpy_load_hours(doc)
          let comfort = @epw.compute_thermal_comfort(doc)
          let cert = @epw.audit_epw(doc)
          match @epw.compute_design_days(doc) {
            Err(e) => {
              let err_json : Json = {
                "fixture": ToJson::to_json(name),
                "ok": ToJson::to_json(false),
                "error": ToJson::to_json(e),
              }
              println(err_json.stringify())
            }
            Ok(design) =>
              match @epw.compute_wind_rose(doc) {
                Err(e) => {
                  let err_json : Json = {
                    "fixture": ToJson::to_json(name),
                    "ok": ToJson::to_json(false),
                    "error": ToJson::to_json(e),
                  }
                  println(err_json.stringify())
                }
                Ok(wind) => {
                  let row : Json = {
                    "fixture": ToJson::to_json(name),
                    "station": ToJson::to_json(doc.station_label()),
                    "records": ToJson::to_json(doc.records.length()),
                    "certified": ToJson::to_json(cert.certified),
                    "closure_rmse": ToJson::to_json(
                      cert.solar_closure_rmse_wh_m2,
                    ),
                    "max_kt": ToJson::to_json(cert.max_clearness_index_kt),
                    "rh_rmse": ToJson::to_json(cert.rh_magnus_rmse_pct),
                    "unit_inv_err": ToJson::to_json(
                      cert.temp_unit_invariance_err,
                    ),
                    "mean_db_c": ToJson::to_json(summary.annual_mean_db_c),
                    "annual_ghi_kwh_m2": ToJson::to_json(
                      summary.annual_ghi_kwh_m2,
                    ),
                    "hdd_hourly": ToJson::to_json(dd.annual_hdd_hourly),
                    "cdd_hourly": ToJson::to_json(dd.annual_cdd_hourly),
                    "hdh": ToJson::to_json(dd.annual_hdh),
                    "cdh": ToJson::to_json(dd.annual_cdh),
                    "enthalpy_cooling_hours": ToJson::to_json(
                      enth.enthalpy_cooling_hours,
                    ),
                    "sensible_cooling_hours": ToJson::to_json(
                      enth.sensible_cooling_hours,
                    ),
                    "latent_cooling_hours": ToJson::to_json(
                      enth.latent_cooling_hours,
                    ),
                    "cooling_04_db_c": ToJson::to_json(design.cooling_04_db_c),
                    "cooling_04_mcwb_c": ToJson::to_json(
                      design.cooling_04_mcwb_c,
                    ),
                    "heating_996_db_c": ToJson::to_json(design.heating_996_db_c),
                    "prevailing_wind": ToJson::to_json(wind.prevailing_sector),
                    "adaptive_80_hours": ToJson::to_json(
                      comfort.adaptive_80_hours,
                    ),
                    "sha256": ToJson::to_json(cert.canonical_sha256_hex),
                  }
                  println(row.stringify())
                }
              }
          }
        }
      }
    }
  }
}

///|
fn main {
  let names : Array[String] = [
    "temperate_tmy", "hot_arid_tmy", "cold_subarctic_tmy", "temperate_future_2050",
    "temperate_leap_8784", "southern_temperate_tmy", "arctic_polar_tmy",
  ]
  for i in 0..<names.length() {
    emit_fixture_audit(names[i])
  }
}
