///|
fn main {
  let doc = @epw.fixture_temperate_tmy()
  let summary = @epw.compute_solar_summary(doc)
  let hdd_cdd = @epw.compute_hdd_cdd(doc)
  let comfort = @epw.compute_thermal_comfort(doc)
  let cert = @epw.audit_epw(doc)
  match @epw.compute_design_days(doc) {
    Err(e) => println("ERROR design_days: " + ToJson::to_json(e).stringify())
    Ok(design) =>
      match @epw.compute_wind_rose(doc) {
        Err(e) => println("ERROR wind_rose: " + ToJson::to_json(e).stringify())
        Ok(wind_rose) =>
          println(
            @epw.render_climate_html(
              doc, summary, hdd_cdd, design, wind_rose, comfort, cert,
            ),
          )
      }
  }
}
