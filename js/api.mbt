///|
const SCHEMA_V1 : String = "moonbit.epw.v1"

///|
fn error_envelope(e : @epw.EpwError) -> Json {
  {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json(SCHEMA_V1),
    "error": ToJson::to_json(e),
  }
}

///|
/// Inspect an EnergyPlus Weather (`.epw`) document and return all 8 headers, record count, and SHA-256 digest.
#export_name("inspect_json")
pub fn inspect_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let canonical = @epw.serialize_epw(doc)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "station_label": ToJson::to_json(doc.station_label()),
        "location": ToJson::to_json(doc.location),
        "design_conditions": ToJson::to_json(doc.design_conditions),
        "typical_extreme_periods": ToJson::to_json(doc.typical_extreme_periods),
        "ground_temperatures": ToJson::to_json(doc.ground_temperatures),
        "holidays_dst": ToJson::to_json(doc.holidays_dst),
        "comments_1": ToJson::to_json(doc.comments_1),
        "comments_2": ToJson::to_json(doc.comments_2),
        "data_periods": ToJson::to_json(doc.data_periods),
        "record_count": ToJson::to_json(doc.records.length()),
        "canonical_sha256_hex": ToJson::to_json(
          @epw.sha256_string_hex(canonical),
        ),
      }
    }
  }
  out.stringify()
}

///|
/// Compute monthly and annual solar irradiation (`kWh/m²`), peak sun hours, and core climate statistics.
#export_name("summary_json")
pub fn summary_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let summary = @epw.compute_solar_summary(doc)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "summary": ToJson::to_json(summary),
      }
    }
  }
  out.stringify()
}

///|
/// Compute Heating and Cooling Degree Days (`HDD` / `CDD`) in Celsius (`"c"`) or Fahrenheit (`"f"`).
#export_name("hdd_cdd_json")
pub fn hdd_cdd_json(
  text : String,
  hdd_base_c : Double,
  cdd_base_c : Double,
  unit_str : String,
) -> String {
  let unit : Result[@epw.TempUnit, @epw.EpwError] = if unit_str == "c" ||
    unit_str == "C" ||
    unit_str == "celsius" {
    Ok(@epw.TempUnit::Celsius)
  } else if unit_str == "f" || unit_str == "F" || unit_str == "fahrenheit" {
    Ok(@epw.TempUnit::Fahrenheit)
  } else {
    Err(
      @epw.EpwError::InvalidParameter(
        "unit must be 'c' or 'f', got '" + unit_str + "'",
      ),
    )
  }
  let out : Json = match unit {
    Err(e) => error_envelope(e)
    Ok(u) =>
      match @epw.parse_epw(text) {
        Err(e) => error_envelope(e)
        Ok(doc) => {
          let report = @epw.compute_hdd_cdd(
            doc,
            hdd_base_c~,
            cdd_base_c~,
            unit=u,
          )
          let enthalpy = @epw.compute_enthalpy_load_hours(doc)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "station_label": ToJson::to_json(doc.station_label()),
            "degree_days": ToJson::to_json(report),
            "enthalpy_loads": ToJson::to_json(enthalpy),
          }
        }
      }
  }
  out.stringify()
}

///|
/// Compute ASHRAE climatic design conditions (`0.4%`/`1.0%`/`2.0%` cooling + MCWB, `99.0%`/`99.6%` heating).
#export_name("design_days_json")
pub fn design_days_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) =>
      match @epw.compute_design_days(doc) {
        Err(e) => error_envelope(e)
        Ok(report) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "station_label": ToJson::to_json(doc.station_label()),
            "design_days": ToJson::to_json(report),
          }
      }
  }
  out.stringify()
}

///|
/// Compute a 16-sector compass Wind Rose distribution with calm percentage and speed bins.
#export_name("wind_rose_json")
pub fn wind_rose_json(text : String, calm_threshold_ms : Double) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) =>
      match @epw.compute_wind_rose(doc, calm_threshold_ms~) {
        Err(e) => error_envelope(e)
        Ok(report) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "station_label": ToJson::to_json(doc.station_label()),
            "wind_rose": ToJson::to_json(report),
          }
      }
  }
  out.stringify()
}

///|
/// Compute ASHRAE 55-2020 adaptive comfort (`80%`/`90%`) and 6-zone bioclimatic hours.
#export_name("comfort_json")
pub fn comfort_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let report = @epw.compute_thermal_comfort(doc)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "station_label": ToJson::to_json(doc.station_label()),
        "comfort": ToJson::to_json(report),
      }
    }
  }
  out.stringify()
}

///|
/// Compute ASHRAE enthalpy-based sensible and latent cooling load hours.
#export_name("enthalpy_loads_json")
pub fn enthalpy_loads_json(
  text : String,
  sensible_base_c : Double,
  latent_w_base_kg_kg : Double,
  enthalpy_base_kj_kg : Double,
) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let report = @epw.compute_enthalpy_load_hours(
        doc,
        sensible_base_c~,
        latent_w_base_kg_kg~,
        enthalpy_base_kj_kg~,
      )
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "station_label": ToJson::to_json(doc.station_label()),
        "enthalpy_loads": ToJson::to_json(report),
      }
    }
  }
  out.stringify()
}

///|
/// Run independent physical solar-closure, clearness-index, chronological, and psychrometric QC audit.
#export_name("audit_json")
pub fn audit_json(
  text : String,
  max_missing_pct : Double,
  max_closure_rmse : Double,
  max_closure_max : Double,
  max_night_rad : Double,
  max_kt : Double,
  dp_tol_c : Double,
  max_rh_err : Double,
  max_p_dev : Double,
  require_full_year : Bool,
) -> String {
  let cfg : @epw.AuditConfig = {
    max_missing_rate_pct: max_missing_pct,
    max_solar_closure_rmse_wh_m2: max_closure_rmse,
    max_solar_closure_max_err_wh_m2: max_closure_max,
    max_night_rad_wh_m2: max_night_rad,
    max_clearness_index_kt: max_kt,
    dew_point_tolerance_c: dp_tol_c,
    max_rh_discrepancy_pct: max_rh_err,
    max_pressure_rel_dev: max_p_dev,
    require_full_year,
  }
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let cert = @epw.audit_epw(doc, config=cfg)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "audit": ToJson::to_json(cert),
      }
    }
  }
  out.stringify()
}

///|
/// Compare two `.epw` climate files against configurable HDD/CDD, mean temperature, GHI, and design-day gates.
#export_name("diff_json")
pub fn diff_json(
  text_a : String,
  text_b : String,
  hdd_base_c : Double,
  cdd_base_c : Double,
  max_temp_delta : Double,
  max_dd_delta : Double,
  max_ghi_rel : Double,
  max_design_delta : Double,
) -> String {
  let out : Json = match @epw.parse_epw(text_a) {
    Err(e) => error_envelope(e)
    Ok(doc_a) =>
      match @epw.parse_epw(text_b) {
        Err(e) => error_envelope(e)
        Ok(doc_b) =>
          match
            @epw.diff_epw(
              doc_a,
              doc_b,
              hdd_base_c~,
              cdd_base_c~,
              max_temp_delta_c=max_temp_delta,
              max_dd_delta~,
              max_ghi_rel_diff=max_ghi_rel,
              max_design_delta_c=max_design_delta,
            ) {
            Err(e) => error_envelope(e)
            Ok(report) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "diff": ToJson::to_json(report),
              }
          }
      }
  }
  out.stringify()
}

///|
/// Parse and losslessly serialize an `.epw` file back to canonical LF-terminated EnergyPlus Weather text.
#export_name("roundtrip_json")
pub fn roundtrip_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) => {
      let rendered = @epw.serialize_epw(doc)
      match @epw.parse_epw(rendered) {
        Err(e) => error_envelope(e)
        Ok(doc2) => {
          let exact_eq = doc == doc2
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "record_count": ToJson::to_json(doc.records.length()),
            "exact_roundtrip_eq": ToJson::to_json(exact_eq),
            "sha256_hex": ToJson::to_json(@epw.sha256_string_hex(rendered)),
            "content": ToJson::to_json(rendered),
          }
        }
      }
    }
  }
  out.stringify()
}

///|
/// Render offline Monthly Temperature/Comfort + Solar Irradiation SVG chart (or JSON error envelope).
#export_name("render_svg_climate")
pub fn render_svg_climate(text : String, title : String) -> String {
  match @epw.parse_epw(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(doc) => {
      let summary = @epw.compute_solar_summary(doc)
      let comfort = @epw.compute_thermal_comfort(doc)
      let cert = @epw.audit_epw(doc)
      @epw.render_climate_svg(doc, summary, comfort, cert, title~)
    }
  }
}

///|
/// Render offline 16-Sector Polar Wind Rose SVG chart (or JSON error envelope).
#export_name("render_svg_wind_rose")
pub fn render_svg_wind_rose(
  text : String,
  title : String,
  calm_threshold_ms : Double,
) -> String {
  match @epw.parse_epw(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(doc) =>
      match @epw.compute_wind_rose(doc, calm_threshold_ms~) {
        Err(e) => error_envelope(e).stringify()
        Ok(wind_rose) => {
          let cert = @epw.audit_epw(doc)
          @epw.render_wind_rose_svg(doc, wind_rose, cert, title~)
        }
      }
  }
}

///|
/// Render complete offline HTML5 Building-Energy & HVAC Climate Report (or JSON error envelope).
#export_name("render_html_report")
pub fn render_html_report(text : String, title : String) -> String {
  match @epw.parse_epw(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(doc) =>
      match @epw.compute_design_days(doc) {
        Err(e) => error_envelope(e).stringify()
        Ok(design) =>
          match @epw.compute_wind_rose(doc) {
            Err(e) => error_envelope(e).stringify()
            Ok(wind_rose) => {
              let summary = @epw.compute_solar_summary(doc)
              let hdd_cdd = @epw.compute_hdd_cdd(doc)
              let comfort = @epw.compute_thermal_comfort(doc)
              let cert = @epw.audit_epw(doc)
              @epw.render_climate_html(
                doc,
                summary,
                hdd_cdd,
                design,
                wind_rose,
                comfort,
                cert,
                title~,
              )
            }
          }
      }
  }
}

///|
/// Compute tilted-surface Plane-of-Array (POA) solar irradiation summary (`hay-davies` or `isotropic`).
#export_name("poa_json")
pub fn poa_json(
  text : String,
  tilt_deg : Double,
  surface_azimuth_deg : Double,
  default_albedo : Double,
  model_str : String,
) -> String {
  let model_res : Result[@epw.PoaModel, @epw.EpwError] = if model_str ==
    "hay-davies" ||
    model_str == "hay_davies" ||
    model_str == "HayDavies" {
    Ok(@epw.PoaModel::HayDavies)
  } else if model_str == "isotropic" || model_str == "Isotropic" {
    Ok(@epw.PoaModel::Isotropic)
  } else {
    Err(
      @epw.EpwError::InvalidParameter(
        "model must be 'hay-davies' or 'isotropic', got '" + model_str + "'",
      ),
    )
  }
  let out : Json = match model_res {
    Err(e) => error_envelope(e)
    Ok(model) =>
      match @epw.parse_epw(text) {
        Err(e) => error_envelope(e)
        Ok(doc) =>
          match
            @epw.compute_tilted_solar_summary(
              doc,
              tilt_deg~,
              surface_azimuth_deg~,
              default_albedo~,
              model~,
            ) {
            Err(e) => error_envelope(e)
            Ok(report) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "station_label": ToJson::to_json(doc.station_label()),
                "poa": ToJson::to_json(report),
              }
          }
      }
  }
  out.stringify()
}

///|
/// Compute moist-air-density-corrected hourly and annual wind power density (`W/m²`, `kWh/m²`, NREL class).
#export_name("wind_power_json")
pub fn wind_power_json(text : String) -> String {
  let out : Json = match @epw.parse_epw(text) {
    Err(e) => error_envelope(e)
    Ok(doc) =>
      match @epw.compute_wind_power_density(doc) {
        Err(e) => error_envelope(e)
        Ok(report) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "station_label": ToJson::to_json(doc.station_label()),
            "wind_power": ToJson::to_json(report),
          }
      }
  }
  out.stringify()
}

///|
/// Export an `.epw` document as a standardized hourly CSV table with derived solar/psychrometric/POA columns.
/// Pass `tilt_deg < 0.0` to omit POA columns; pass `tilt_deg >= 0.0` to include tilted POA columns.
#export_name("export_csv_text")
pub fn export_csv_text(
  text : String,
  tilt_deg : Double,
  surface_azimuth_deg : Double,
  default_albedo : Double,
  model_str : String,
) -> String {
  let model_res : Result[@epw.PoaModel, @epw.EpwError] = if model_str ==
    "hay-davies" ||
    model_str == "hay_davies" ||
    model_str == "HayDavies" {
    Ok(@epw.PoaModel::HayDavies)
  } else if model_str == "isotropic" || model_str == "Isotropic" {
    Ok(@epw.PoaModel::Isotropic)
  } else {
    Err(
      @epw.EpwError::InvalidParameter(
        "model must be 'hay-davies' or 'isotropic', got '" + model_str + "'",
      ),
    )
  }
  match model_res {
    Err(e) => error_envelope(e).stringify()
    Ok(model) =>
      match @epw.parse_epw(text) {
        Err(e) => error_envelope(e).stringify()
        Ok(doc) =>
          if tilt_deg < 0.0 {
            @epw.export_hourly_csv(doc)
          } else if tilt_deg > 180.0 ||
            surface_azimuth_deg < 0.0 ||
            surface_azimuth_deg > 360.0 ||
            default_albedo < 0.0 ||
            default_albedo > 1.0 {
            error_envelope(
              @epw.EpwError::InvalidParameter(
                "Invalid POA parameters for CSV export",
              ),
            ).stringify()
          } else {
            @epw.export_hourly_csv(
              doc,
              tilt_deg~,
              surface_azimuth_deg~,
              default_albedo~,
              model~,
            )
          }
      }
  }
}

///|
/// Export any built-in analytical climate fixture as canonical `.epw` text.
#export_name("export_fixture_text")
pub fn export_fixture_text(name : String) -> String {
  match @epw.generate_fixture_epw(name) {
    Ok(doc) => @epw.serialize_epw(doc)
    Err(e) => error_envelope(e).stringify()
  }
}
