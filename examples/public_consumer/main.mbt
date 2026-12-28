///|
fn main {
  let base_doc = @epw.fixture_temperate_tmy()
  let epw_text = @epw.serialize_epw(base_doc)
  match @epw.parse_epw(epw_text) {
    Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
    Ok(doc) => {
      let roundtrip_ok = doc == base_doc
      let summary = @epw.compute_solar_summary(doc)
      let dd_c = @epw.compute_hdd_cdd(doc, hdd_base_c=18.0, cdd_base_c=18.0, unit=@epw.TempUnit::Celsius)
      let dd_f = @epw.compute_hdd_cdd(doc, hdd_base_c=18.0, cdd_base_c=18.0, unit=@epw.TempUnit::Fahrenheit)
      let unit_drift = (@epw.delta_f_to_c(dd_f.annual_hdd_hourly) - dd_c.annual_hdd_hourly).abs() /
        dd_c.annual_hdd_hourly
      let comfort = @epw.compute_thermal_comfort(doc)
      let cert = @epw.audit_epw(doc)
      let defect_cert = @epw.audit_epw(@epw.fixture_defective_audit())
      let future_doc = @epw.fixture_temperate_future_2050()
      match @epw.compute_design_days(doc) {
        Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
        Ok(design) =>
          match @epw.compute_wind_rose(doc) {
            Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
            Ok(wind_rose) =>
              match @epw.diff_epw(doc, future_doc, max_temp_delta_c=0.5) {
                Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
                Ok(diff_res) => {
                  let climate_svg = @epw.render_climate_svg(doc, summary, comfort, cert)
                  let wind_svg = @epw.render_wind_rose_svg(doc, wind_rose, cert)
                  let html = @epw.render_climate_html(
                    doc, summary, dd_c, design, wind_rose, comfort, cert,
                  )
                  let payload : Json = {
                    "ok": ToJson::to_json(true),
                    "record_count": ToJson::to_json(doc.records.length()),
                    "roundtrip_ok": ToJson::to_json(roundtrip_ok),
                    "certified": ToJson::to_json(cert.certified),
                    "defect_rejected": ToJson::to_json(!defect_cert.certified),
                    "closure_rmse": ToJson::to_json(cert.solar_closure_rmse_wh_m2),
                    "unit_drift": ToJson::to_json(unit_drift),
                    "annual_ghi_kwh_m2": ToJson::to_json(summary.annual_ghi_kwh_m2),
                    "hdd_hourly": ToJson::to_json(dd_c.annual_hdd_hourly),
                    "cdd_hourly": ToJson::to_json(dd_c.annual_cdd_hourly),
                    "cooling_04_db_c": ToJson::to_json(design.cooling_04_db_c),
                    "cooling_04_mcwb_c": ToJson::to_json(design.cooling_04_mcwb_c),
                    "heating_996_db_c": ToJson::to_json(design.heating_996_db_c),
                    "prevailing_wind": ToJson::to_json(wind_rose.prevailing_sector),
                    "adaptive_80_hours": ToJson::to_json(comfort.adaptive_80_hours),
                    "future_diff_exceeded": ToJson::to_json(!diff_res.within_tolerance),
                    "sha256": ToJson::to_json(cert.canonical_sha256_hex),
                    "climate_svg_len": ToJson::to_json(climate_svg.length()),
                    "wind_svg_len": ToJson::to_json(wind_svg.length()),
                    "html_len": ToJson::to_json(html.length()),
                  }
                  println(payload.stringify())
                }
              }
          }
      }
    }
  }
}
