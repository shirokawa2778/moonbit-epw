///|
fn main {
  let doc = @epw.fixture_temperate_tmy()
  let summary = @epw.compute_solar_summary(doc)
  let comfort = @epw.compute_thermal_comfort(doc)
  let cert = @epw.audit_epw(doc)
  println(@epw.render_climate_svg(doc, summary, comfort, cert))
}
