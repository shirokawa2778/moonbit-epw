///|
fn main {
  let base_doc = @epw.fixture_temperate_tmy()
  let epw_text = @epw.serialize_epw(base_doc)
  match @epw.parse_epw(epw_text) {
    Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
    Ok(doc) => {
      let roundtrip_ok = doc == base_doc
      // Verify UTF-16 LE BOM pure-MoonBit byte parser parity across all 3 backends
      let u16_arr : Array[Byte] = Array(capacity=2 + epw_text.length() * 2)
      u16_arr.push(b'\xFF')
      u16_arr.push(b'\xFE')
      for i in 0..<epw_text.length() {
        let cu = epw_text[i].to_int()
        u16_arr.push((cu & 0xFF).to_byte())
        u16_arr.push(((cu >> 8) & 0xFF).to_byte())
      }
      let utf16_ok = match @epw.parse_epw_bytes(Bytes::from_array(u16_arr)) {
        Ok(d16) => d16 == base_doc
        Err(_) => false
      }
      let summary = @epw.compute_solar_summary(doc)
      let dd_c = @epw.compute_hdd_cdd(doc, hdd_base_c=18.0, cdd_base_c=18.0, unit=@epw.TempUnit::Celsius)
      let dd_f = @epw.compute_hdd_cdd(doc, hdd_base_c=18.0, cdd_base_c=18.0, unit=@epw.TempUnit::Fahrenheit)
      let enth = @epw.compute_enthalpy_load_hours(doc)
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
                Ok(diff_res) =>
                  match
                    @epw.compute_tilted_solar_summary(
                      doc,
                      tilt_deg=40.0,
                      surface_azimuth_deg=180.0,
                    ) {
                    Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
                    Ok(poa) =>
                      match @epw.compute_wind_power_density(doc) {
                        Err(e) => println("{\"ok\":false,\"error\":" + ToJson::to_json(e).stringify() + "}")
                        Ok(wpd) => {
                          let csv_text = @epw.export_hourly_csv(
                            doc,
                            tilt_deg=40.0,
                            surface_azimuth_deg=180.0,
                          )
                          let climate_svg = @epw.render_climate_svg(doc, summary, comfort, cert)
                          let wind_svg = @epw.render_wind_rose_svg(doc, wind_rose, cert)
                          let html = @epw.render_climate_html(
                            doc, summary, dd_c, design, wind_rose, comfort, cert,
                          )
                          let payload : Json = {
                            "ok": ToJson::to_json(true),
                            "record_count": ToJson::to_json(doc.records.length()),
                            "roundtrip_ok": ToJson::to_json(roundtrip_ok),
                            "utf16_ok": ToJson::to_json(utf16_ok),
                            "certified": ToJson::to_json(cert.certified),
                            "defect_rejected": ToJson::to_json(!defect_cert.certified),
                            "closure_rmse": ToJson::to_json(cert.solar_closure_rmse_wh_m2),
                            "max_kt": ToJson::to_json(cert.max_clearness_index_kt),
                            "unit_drift": ToJson::to_json(unit_drift),
                            "annual_ghi_kwh_m2": ToJson::to_json(summary.annual_ghi_kwh_m2),
                            "annual_poa_40s_kwh_m2": ToJson::to_json(poa.annual_poa_total_kwh_m2),
                            "poa_gain_pct": ToJson::to_json(poa.transposition_gain_pct),
                            "mean_air_density_kg_m3": ToJson::to_json(wpd.mean_air_density_kg_m3),
                            "mean_wind_power_w_m2": ToJson::to_json(wpd.mean_wind_power_density_w_m2),
                            "hdd_hourly": ToJson::to_json(dd_c.annual_hdd_hourly),
                            "cdd_hourly": ToJson::to_json(dd_c.annual_cdd_hourly),
                            "annual_hdh": ToJson::to_json(dd_c.annual_hdh),
                            "enthalpy_cooling_hours": ToJson::to_json(enth.enthalpy_cooling_hours),
                            "cooling_04_db_c": ToJson::to_json(design.cooling_04_db_c),
                            "cooling_04_mcwb_c": ToJson::to_json(design.cooling_04_mcwb_c),
                            "heating_996_db_c": ToJson::to_json(design.heating_996_db_c),
                            "prevailing_wind": ToJson::to_json(wind_rose.prevailing_sector),
                            "adaptive_80_hours": ToJson::to_json(comfort.adaptive_80_hours),
                            "future_diff_exceeded": ToJson::to_json(!diff_res.within_tolerance),
                            "sha256": ToJson::to_json(cert.canonical_sha256_hex),
                            "csv_len": ToJson::to_json(csv_text.length()),
                            "csv_sha256": ToJson::to_json(@epw.sha256_string_hex(csv_text)),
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
  }
}
