# MoonBit EPW Executable Public API Guide (`README.mbt.md`)

All code snippets below are executable MoonBit documentation tests (`mbt check`) compiled and verified automatically by `moon test` across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Parse, Serialize, and Verify Lossless 8,760-Hour EPW Round-Trip

```mbt check
///|
test "readme lossless 8760h EPW codec round-trip and SHA-256 digest" {
  let original = @epw.fixture_temperate_tmy()
  let epw_text = @epw.serialize_epw(original)
  let parsed = @epw.parse_epw(epw_text).unwrap()
  assert_eq(parsed.records.length(), 8760)
  assert_eq(parsed, original)
  assert_eq(@epw.sha256_string_hex(epw_text).length(), 64)
}
```

## 2. Independent Physical Solar-Closure & Psychrometric Quality-Control Audit

```mbt check
///|
test "readme solar radiation closure QC audit and fail-closed defective rejection" {
  let healthy = @epw.audit_epw(@epw.fixture_temperate_tmy())
  assert_true(healthy.certified)
  assert_true(healthy.solar_closure_rmse_wh_m2 < 0.05)
  assert_true(healthy.rh_magnus_rmse_pct < 0.05)
  assert_true(healthy.temp_unit_invariance_err < 1.0e-12)

  let defective = @epw.audit_epw(@epw.fixture_defective_audit())
  assert_eq(defective.certified, false)
  assert_true(defective.nighttime_rad_violations >= 1)
  assert_true(defective.dew_point_exceeds_dry_bulb_count >= 1)
}
```

## 3. Heating/Cooling Degree Days & Celsius-vs-Fahrenheit Unit Invariance

```mbt check
///|
test "readme HDD/CDD degree-days and Celsius-vs-Fahrenheit unit invariance" {
  let doc = @epw.fixture_hot_arid_tmy()
  let dd_c = @epw.compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=@epw.TempUnit::Celsius,
  )
  let dd_f = @epw.compute_hdd_cdd(
    doc,
    hdd_base_c=18.0,
    cdd_base_c=18.0,
    unit=@epw.TempUnit::Fahrenheit,
  )
  assert_true(dd_c.annual_cdd_hourly > 2500.0)
  assert_true(
    (@epw.delta_f_to_c(dd_f.annual_cdd_hourly) - dd_c.annual_cdd_hourly).abs() /
    dd_c.annual_cdd_hourly <
    1.0e-12,
  )
}
```

## 4. ASHRAE Design Days, 16-Sector Wind Rose & ASHRAE 55 Adaptive Comfort

```mbt check
///|
test "readme ASHRAE design days, 16-sector wind rose, and ASHRAE 55 comfort" {
  let doc = @epw.fixture_temperate_tmy()
  let design = @epw.compute_design_days(doc).unwrap()
  assert_true(design.cooling_04_db_c > 30.0)
  assert_true(design.cooling_04_mcwb_c < design.cooling_04_db_c)
  assert_true(design.heating_996_db_c < -5.0)

  let rose = @epw.compute_wind_rose(doc).unwrap()
  assert_eq(rose.sectors.length(), 16)
  assert_eq(rose.valid_hours, 8760)

  let comfort = @epw.compute_thermal_comfort(doc)
  let total_zones = comfort.comfort_static_hours +
    comfort.natural_ventilation_hours +
    comfort.dehumidification_hours +
    comfort.active_cooling_hours +
    comfort.passive_solar_heating_hours +
    comfort.active_heating_hours
  assert_eq(total_zones, comfort.valid_hours)
}
```

## 5. Climate Snapshot Diff Gate & Offline SVG / HTML5 Report Export

```mbt check
///|
test "readme baseline vs 2050 diff gate and offline SVG/HTML export" {
  let base = @epw.fixture_temperate_tmy()
  let future = @epw.fixture_temperate_future_2050()
  let diff = @epw.diff_epw(base, future, max_temp_delta_c=0.5).unwrap()
  assert_eq(diff.within_tolerance, false)
  assert_true((diff.mean_temp_delta_c - 2.5).abs() < 0.05)

  let summary = @epw.compute_solar_summary(base)
  let dd = @epw.compute_hdd_cdd(base)
  let design = @epw.compute_design_days(base).unwrap()
  let rose = @epw.compute_wind_rose(base).unwrap()
  let comfort = @epw.compute_thermal_comfort(base)
  let cert = @epw.audit_epw(base)

  let climate_svg = @epw.render_climate_svg(base, summary, comfort, cert)
  let rose_svg = @epw.render_wind_rose_svg(base, rose, cert)
  let html = @epw.render_climate_html(
    base, summary, dd, design, rose, comfort, cert,
  )
  assert_true(climate_svg.has_prefix("<svg "))
  assert_true(rose_svg.has_prefix("<svg "))
  assert_true(html.has_prefix("<!DOCTYPE html>"))
}
```
