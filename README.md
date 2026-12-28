# moonbit-epw (`shirokawa2778/epw`)

Clean-room pure MoonBit 1.0 (`moonc >= 1.0.0-rc1`, verified on `moonc v1.0.0-rc3+59b6157b9`) full-standard **U.S. DOE EnergyPlus Weather (`.epw`)** 8,760-hour / 8,784-hour climate file codec, physical solar-radiation & psychrometric quality-control auditor, HVAC climatic design-day, enthalpy cooling-load & ASHRAE 55 thermal-comfort analyzer, and offline SVG/HTML climate visualization engine.

- **Zero third-party runtime dependencies** (only `moonbitlang/core`), **zero C FFI**, **zero library `unwrap()` / `panic()` / `abort()` / `todo()` / `Err(_) => ()` / `_ => ()`**.
- **Full multi-encoding byte parser (`parse_epw_bytes`)**: handles UTF-8, UTF-8 BOM, **UTF-16 LE BOM**, and **UTF-16 BE BOM** + CRLF/LF identically across all 3 backends while rejecting invalid UTF-8 sequences, overlong encodings, embedded NULs, odd-byte UTF-16, and unpaired surrogates fail-closed.
- **3-backend verified parity**: JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) produce identical FIPS 180-4 SHA-256 digests and `< 1e-12` numerical parity across **7 full-year climates (61,344 hourly 35-column records)** spanning Northern Hemisphere, Southern Hemisphere, Arctic polar day/night, desert, future 2050 warming, and 8,784-hour leap-year datasets.
- **Independent Python 3 + NumPy/SciPy oracle verified**: `< 2.4e-15` solar closure, `0.00e+00` clearness index $k_t$, `< 2.4e-16` Magnus-Tetens RH, `< 7.2e-15` SciPy `brentq` thermodynamic wet-bulb, `< 9.4e-16` ASHRAE enthalpy cooling load indices, and `< 1.9e-12` HDD/CDD/HDH/CDH.

> **Live package**: Published on `mooncakes.io` at [`shirokawa2778/epw@0.1.0`](https://mooncakes.io/docs/shirokawa2778/epw) (`moon add shirokawa2778/epw@0.1.0`) · GitHub: [`shirokawa2778/moonbit-epw`](https://github.com/shirokawa2778/moonbit-epw) · Verified green GitHub Actions CI (`Run 52349227080`, `moonc v1.0.0-rc3`).

---

## 1. Repository & Module Architecture

| Path / Module | Role & Key Public APIs |
|---|---|
| `types.mbt` | Complete normative data model: all 8 EPW header structs, 35-column `EpwRecord`, `EpwDocument`, `EpwError` (with 1-based line numbers & `InvalidEncoding`), `TempUnit`, 18 `is_missing_*` EnergyPlus sentinel detectors, `AuditConfig`, `EpwAuditCertificate`, `DegreeDaysReport`, `EnthalpyLoadReport`, `DesignDaysReport`, `ClimateSummary`, `WindRoseReport`, `ThermalComfortReport`, `EpwDiffReport` |
| `parser.mbt` | Zero-copy `StringView` fail-closed `.epw` text parser (`parse_epw`) & strict multi-encoding byte decoder (`decode_epw_bytes`, `parse_epw_bytes`) supporting UTF-8, UTF-8 BOM, UTF-16 LE/BE BOM, CRLF/LF, leading-dot floats (`.999`), scientific notation, 8,760h/8,784h leap years, and sub-hourly `records_per_hour` |
| `writer.mbt` | Lossless canonical LF-terminated `.epw` serializer (`serialize_epw`) preserving all 8 headers (including commas in comments, optional soil thermal properties, arbitrary `DESIGN CONDITIONS`) and all 35 hourly columns |
| `solar_psychro.mbt` | Spencer (1971)/NOAA solar declination, equation of time, solar zenith angle $\theta_z$, extraterrestrial irradiance (`compute_solar_position`, `solar_position_for_record`), clearness index $k_t = GHI / ETR_h$ (`compute_clearness_index`), Alduchov-Eskridge (1996) Magnus-Tetens RH/dew-point (`sat_vapor_pressure_pa`, `rh_from_db_dp`, `dew_point_from_db_rh`), exact ASHRAE adiabatic-saturation wet-bulb solver (`wet_bulb_temperature_c`, `compute_psychro_state`), ISO 2533 ISA pressure (`isa_standard_pressure_pa`), and `°C`/`°F` conversions |
| `audit.mbt` | Independent fail-closed physical QC gate (`audit_epw`): chronological continuity, leap-year header consistency, 9-variable missing-value rates, daytime solar closure `|GHI - (DHI + DNI*cos(theta_z))|`, daytime clearness index $k_t \le 1.2$ bounds, nighttime zero-radiation check, negative radiation rejection, $T_{dp} \le T_{db} + \varepsilon$ & Magnus-Tetens RH cross-check, wind bounds, ISA barometric altitude check, `°C`/`°F` unit invariance (`< 1e-12`), non-zero daytime sample anti-illusion gate, and canonical SHA-256 |
| `analytics.mbt` | Hourly & daily-mean `HDD`/`CDD` + `HDH`/`CDH` (`compute_hdd_cdd`), ASHRAE enthalpy-based sensible/latent cooling load hours & energy indices (`compute_enthalpy_load_hours`), ASHRAE `0.4%/1.0%/2.0%` cooling dry-bulb + `MCWB` + enthalpy & `99.0%/99.6%` heating (`compute_design_days`), monthly/annual `GHI`/`DNI`/`DHI` & peak sun hours (`compute_solar_summary`), 16-sector Wind Rose (`compute_wind_rose`), ANSI/ASHRAE 55-2020 `80%/90%` adaptive comfort + strictly exhaustive 6-zone bioclimatic hours (`compute_thermal_comfort`), and climate snapshot `diff` gate (`diff_epw`) |
| `viz.mbt` | Pure-MoonBit zero-CDN offline visualizers: monthly Dry-Bulb + ASHRAE 55 80% comfort band + GHI/DNI/DHI dual-panel SVG (`render_climate_svg`), 16-sector Polar Wind Rose SVG (`render_wind_rose_svg`), and self-contained HTML5 climate datasheet report (`render_climate_html`) |
| `sha256.mbt` | Streaming FIPS 180-4 SHA-256 digester (`sha256_string_hex`, `sha256_bytes_hex`) for multi-megabyte `.epw` integrity hashing |
| `fixtures.mbt` | 8 clean-room analytical climate generators (`temperate_tmy`, `hot_arid_tmy`, `cold_subarctic_tmy`, `temperate_future_2050`, `temperate_leap_8784`, `southern_temperate_tmy`, `arctic_polar_tmy`, `defective_audit`) |
| `js/api.mbt` & `tools/epw.cjs` | CJS `foreign_library` export (14 `#export_name` functions) and production 11-subcommand Node.js CLI (`schema: "moonbit.epw.v1"`, UTF-8/UTF-16 BOM decoding, `--stdin`/`-`, `--out --exclusive` atomic hard-link writes, exit codes `0`/`2`/`3`) |
| `cmd/*` & `examples/public_consumer` | 4 runnable MoonBit executables (`cmd/main`, `cmd/audit_suite`, `cmd/render_charts`, `cmd/render_report`) + standalone external consumer verified identically on `js`, `wasm-gc`, and `native` |
| `verification/verify_oracle.py` | Strictly offline Python 3 + NumPy/SciPy independent physical oracle & 3-backend cross-parity verifier (not linked or bundled into runtime package) |

---

## 2. Normative U.S. DOE `.epw` Standard Coverage

| Normative Requirement | Implementation Detail |
|---|---|
| **All 8 Official EPW Header Lines** | `LOCATION` (lat/lon/tz/elev bounds-checked), `DESIGN CONDITIONS` (lossless arbitrary ASHRAE tokens), `TYPICAL/EXTREME PERIODS`, `GROUND TEMPERATURES` (multi-depth 12-month arrays + optional soil properties), `HOLIDAYS/DAYLIGHT SAVINGS` (strict `Yes`/`No` `LeapYearObserved`, never silently ignored), `COMMENTS 1` & `COMMENTS 2` (commas preserved verbatim), `DATA PERIODS` (`num_periods >= 1`, `records_per_hour` 1..60) |
| **All 35 Hourly Data Columns** | Full typed parsing & lossless round-trip serialization from `year..minute`, `data_source_flags`, psychrometrics, solar/IR radiation, illuminance, wind, sky cover, visibility/ceiling, present weather, precipitable water, AOD (incl. `.999`), snow, albedo, and liquid precipitation |
| **18 Official Missing-Value Sentinels** | `99.9` (`dry_bulb_c`, `dew_point_c`), `999` (`RH`, `wind_dir`, `wind_speed`, `pw`, `snow_depth`, `albedo`, `liquid_precip`), `9999` (radiation, `zenith_lum`, `visibility`), `99999` (`ceiling`), `999999` (`pressure`, illuminance), `99` (`sky_cover`, `days_since_snow`, `liquid_precip_qty_hr`), `0.999`/`.999` (`aerosol_opt_depth`) |
| **Real-World Encodings & Calendar Regimes** | UTF-8, UTF-8 BOM, UTF-16 LE BOM, UTF-16 BE BOM, CRLF/LF; 8,760h non-leap & 8,784h leap years (Feb 29); sub-hourly `records_per_hour = 2, 4`; Northern Hemisphere, Southern Hemisphere (`lat < 0`), positive/negative longitudes, Arctic polar day (24h sun) & polar night (0h sun) |

---

## 3. Quick Start (MoonBit Library & Runnable Demos)

Executable documentation tests live in [README.mbt.md](README.mbt.md) (`5` `mbt check` tests executed automatically by `moon test`):

```bash
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn

# Runnable pure-MoonBit examples across backends
moon run cmd/main --target js
moon run cmd/audit_suite --target wasm-gc
moon run cmd/render_charts --target js > climate.svg
moon run cmd/render_report --target js > climate_report.html
```

### Pure-MoonBit Public API Snippet

```moonbit
// 1. Parse raw UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM bytes fail-closed
let doc = @epw.parse_epw_bytes(raw_bytes)

// 2. Run independent solar-closure, clearness-index k_t & psychrometric QC audit
let cert = @epw.audit_epw(epw_doc)
// cert.certified, cert.solar_closure_rmse_wh_m2, cert.max_clearness_index_kt, cert.canonical_sha256_hex

// 3. Building-energy, HVAC design-day, enthalpy cooling load, wind rose & ASHRAE 55 comfort
let dd = @epw.compute_hdd_cdd(epw_doc, hdd_base_c=18.0, cdd_base_c=18.0, unit=@epw.TempUnit::Celsius)
let enth = @epw.compute_enthalpy_load_hours(epw_doc) // sensible, latent, simultaneous & economizer hours
let design = @epw.compute_design_days(epw_doc)
let summary = @epw.compute_solar_summary(epw_doc)
let rose = @epw.compute_wind_rose(epw_doc, calm_threshold_ms=0.5)
let comfort = @epw.compute_thermal_comfort(epw_doc)

// 4. Climate snapshot diff gate & pure-MoonBit offline SVG / HTML5 report export
let delta = @epw.diff_epw(baseline_doc, future_2050_doc, max_temp_delta_c=0.5)
let climate_svg = @epw.render_climate_svg(epw_doc, summary, comfort, cert)
let wind_svg = @epw.render_wind_rose_svg(epw_doc, rose_ok, cert)
let html_report = @epw.render_climate_html(epw_doc, summary, dd, design_ok, rose_ok, comfort, cert)
```

---

## 4. Complete 11-Subcommand Node.js CLI Reference (`tools/epw.cjs`)

Build the MoonBit JS CJS bundle once with `moon build --target js --release --deny-warn`. Every JSON envelope includes `"schema": "moonbit.epw.v1"`. All single-input commands accept `<file>`, `--stdin`, or `-` (supporting UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM), plus `--out <file> [--exclusive]` for atomic temp+fsync+hard-link publication.

**Deterministic Exit Codes**: `0` = success / audit certified / diff within tolerance; `2` = usage, I/O, invalid UTF-8/UTF-16, embedded NUL, `--exclusive` target collision, or malformed `.epw`; `3` = QC audit rejected or `diff` gate exceeded.

| # | Subcommand & Exact Invocation | Verified Output on Included Fixtures |
|---|---|---|
| 1 | `node tools/epw.cjs inspect examples/temperate_tmy.epw` | Exit `0`; 8 headers, `record_count: 8760`, `Boulder-Ref, CO, USA (WMO 724699)`, SHA-256 `c72e4e852b25558c...` |
| 2 | `node tools/epw.cjs summary examples/hot_arid_tmy.epw` | Exit `0`; `annual_mean_db_c: 24.20`, `annual_ghi_kwh_m2: 2262.05`, 12 monthly profiles |
| 3 | `node tools/epw.cjs hdd-cdd --hdd-base 18.0 --cdd-base 18.0 --unit c examples/temperate_tmy.epw` | Exit `0`; `HDD_hr: 3056.95`, `CDD_hr: 684.07`, `HDH: 73366.80`, `CDH: 16417.60`, plus `enthalpy_loads` (`1371 h` enthalpy cooling, `1257 h` sensible, `1473 h` latent, `7389 h` economizer, `15368.61 kJ·h/kg`) |
| 4 | `node tools/epw.cjs design-days examples/temperate_tmy.epw` | Exit `0`; `0.4%` cooling `33.00 °C` (`MCWB 23.31 °C`), `99.6%` heating `-10.10 °C`, mean diurnal range |
| 5 | `node tools/epw.cjs wind-rose --calm-threshold 0.5 examples/temperate_tmy.epw` | Exit `0`; 16 compass sectors + 4 speed bins, prevailing `WNW`, mean `3.22 m/s`, calm `10.87%` |
| 6 | `node tools/epw.cjs comfort examples/temperate_tmy.epw` | Exit `0`; ASHRAE 55 `80%` adaptive `1,565 h` (`17.87%`) + exhaustive 6-zone bioclimatic sum = `8,760 h` |
| 7 | `node tools/epw.cjs audit examples/temperate_tmy.epw` / `audit examples/defective_audit.epw` | Healthy -> Exit `0` (`closure_rmse: 0.0289 Wh/m²`, `max_kt: 0.7427`, `rh_rmse: 0.0290%`, `unit_inv_err: 4.46e-16`); Defective -> Exit `3` (`6` QC violations caught); `--max-kt <val>` configurable |
| 8 | `node tools/epw.cjs diff --max-temp-delta 0.5 examples/temperate_tmy.epw examples/temperate_future_2050.epw` | Exit `3`; `mean_temp_delta_c: +2.5011 °C`, `hdd_hourly_delta: -567.56`, `cdd_hourly_delta: +345.33`, `annual_ghi_rel_diff: 3.00%` |
| 9 | `node tools/epw.cjs roundtrip --out rt.epw --exclusive examples/temperate_tmy.epw` | Exit `0`; `exact_roundtrip_eq: true`, `record_count: 8760`, identical SHA-256 |
| 10 | `node tools/epw.cjs render-svg --mode climate --out climate.svg --exclusive examples/temperate_tmy.epw` (or `--mode wind-rose`) | Exit `0`; valid offline `<svg ... </svg>` with `AUDIT CERTIFIED` badge and SHA-256 footer |
| 11 | `node tools/epw.cjs render-html --out report.html --exclusive examples/temperate_tmy.epw` | Exit `0`; `30,274 B` self-contained HTML5 report embedding both inline SVGs, ASHRAE tables, and audit certificate |

---

## 5. Built-In Multi-Climate 8,760h / 8,784h Fixtures

| Fixture | Location & Regime | Records | Audit | Key Measured Physical Signatures |
|---|---|---:|---|---|
| `examples/temperate_tmy.epw` | Boulder-Ref (`40.00°N, -105.25°W, 1,655 m`) | 8,760 | Certified | Mean `11.50 °C`, GHI `1848.85 kWh/m²`, HDD `3056.95`, CDD `684.07`, `0.4%` `33.0 °C`, `99.6%` `-10.1 °C` |
| `examples/hot_arid_tmy.epw` | Phoenix-Ref (`33.43°N, -112.02°W, 339 m`) | 8,760 | Certified | Mean `24.20 °C`, GHI `2262.05 kWh/m²`, HDD `609.33`, CDD `2872.54`, `0.4%` `44.6 °C` (`MCWB 27.09 °C`) |
| `examples/cold_subarctic_tmy.epw` | Fairbanks-Ref (`64.82°N, -147.87°W, 138 m`) | 8,760 | Certified | Mean `-2.40 °C`, GHI `1016.73 kWh/m²`, HDD `7491.07`, CDD `44.79`, `99.6%` `-27.7 °C` |
| `examples/temperate_future_2050.epw` | Boulder-Ref-2050 (`+2.5 °C`, `+3%` GHI) | 8,760 | Certified | Mean `14.00 °C`, GHI `1904.31 kWh/m²`, HDD `2489.39`, CDD `1029.40`, `0.4%` `35.9 °C` |
| `examples/defective_audit.epw` | Multi-fault negative QC fixture | 8,760 | **Rejected (Exit 3)** | Daytime closure fault, nighttime GHI, $T_{dp} > T_{db}$, `wd=425°`, 500h missing burst (`6` violations) |
| `fixture_temperate_leap_8784` | Boulder-Leap-2024 (`LeapYearObserved=Yes`) | 8,784 | Certified | Full 366-day calendar incl. Feb 29 (24h), lossless round-trip & UTF-16/UTF-8 bytes parity |
| `fixture_southern_temperate_tmy` | Sydney-Ref (`-33.87°S, +151.21°E, TZ +10`) | 8,760 | Certified | Austral summer peak in Jan (`> Jul + 8 °C`), Southern Hemisphere solar closure `< 0.05 Wh/m²` |
| `fixture_arctic_polar_tmy` | Tromsø-Ref (`+69.65°N, +18.96°E, TZ +1`) | 8,760 | Certified | 24/24h polar day (Jun 21) & 0/24h polar night (Dec 21), zero NaN/div-by-zero, exact $k_t$ |

---

## 6. Independent Python 3 + NumPy/SciPy Oracle & 3-Backend Benchmarks

Full evidence is maintained in [VALIDATION.md](VALIDATION.md) and reproduced automatically by [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

### Independent Oracle Accuracy (`verification/verify_oracle.py`, Python `3.13.9`, NumPy `2.5.1`, SciPy `1.18.1`)

| Verification Dimension (7 Full-Year Climates = 61,344 Hourly Records) | Max Observed Error vs Python/NumPy/SciPy | Gate |
|---|---:|---|
| Daytime Solar Radiation Closure `|GHI - (DHI + DNI*cos(theta_z))|` | `2.35e-15 Wh/m²` | `< 1e-11` |
| Daytime Clearness Index `k_t = GHI / ETR_h` (incl. Southern & Arctic polar) | `0.00e+00` (exact) | `< 1e-12` |
| Alduchov-Eskridge Magnus-Tetens Relative Humidity RMSE | `2.39e-16 %` | `< 1e-11` |
| ASHRAE Adiabatic-Saturation Wet-Bulb `MCWB` (vs `scipy.optimize.brentq`) | `7.11e-15 °C` | `< 1e-10` |
| ASHRAE Enthalpy Sensible / Latent Cooling Load Indices (`kJ·h/kg`) | `9.38e-16` (rel) | `< 1e-11` |
| Annual `GHI` / `DNI` / `DHI` Irradiation (`kWh/m²`) | `4.32e-12 kWh/m²` | `< 1e-11` |
| Hourly & Daily-Mean `HDD` / `CDD` & `HDH` / `CDH` (`°C` vs `°F` invariance) | `1.82e-12` (`<= 1.74e-15` rel unit inv.) | `< 1e-11` |
| 16-Sector Wind Rose & ASHRAE 55 Adaptive Comfort / 6-Zone Partition | Exact integer match & `< 1e-11` speed | Exact |
| 3-Backend Cross-Parity (`js` vs `wasm-gc` vs `native` on 61,344 records) | Exact SHA-256 & `< 1e-12` float parity | Exact |

### Measured Release End-to-End Benchmarks (`tools/bench_perf.py`, `moonc v1.0.0-rc3+59b6157b9`)

Workload: `cmd/audit_suite` executing **7 full-year climates (61,344 hourly 35-col records, ~10.9 MB)** end-to-end (serialize → parse → solar closure & $k_t$ QC → wet-bulb → HDD/CDD/HDH/CDH → enthalpy loads → ASHRAE design days → 16-sector wind rose → ASHRAE 55 comfort → streaming SHA-256), 1 warmup + 5 timed runs (median):

| Backend | 7-Climate Median (61,344 hrs) | 7-Climate Min | Amortized per 8,760h EPW | Throughput |
|---|---:|---:|---:|---:|
| **Wasm-GC** (`moonrun`) | **630.49 ms** | 624.27 ms | **~90.07 ms / EPW** | ~97,296 records/s |
| **Native** (Release) | **852.80 ms** | 825.68 ms | **~121.83 ms / EPW** | ~71,932 records/s |
| **JavaScript** (Node `v24.18.0`) | **1358.01 ms** | 1258.75 ms | **~194.00 ms / EPW** | ~45,172 records/s |

---

## 7. Conformance Scope & Explicit Out-of-Spec Non-Goals

- **In-Spec Core Scope**: Complete U.S. DOE EnergyPlus Weather (`.epw`) 8-header / 35-column lossless codec, multi-encoding strict byte decoding (`UTF-8` / `UTF-8 BOM` / `UTF-16 LE BOM` / `UTF-16 BE BOM`), 18 official missing-value sentinels, 8,760h/8,784h leap & sub-hourly regimes, global solar position & physical QC audit (closure + $k_t$ + psychrometrics + wind + ISA pressure + unit invariance), HVAC degree-days/hours, enthalpy sensible/latent cooling loads, ASHRAE climatic design days, 16-sector wind rose, ASHRAE 55 adaptive comfort, snapshot `diff` gate, offline SVG/HTML visualizers, and CJS CLI.
- **Out-of-Spec Non-Goals**: Full dynamic multi-zone building thermal-network / CFD simulation engines (such as EnergyPlus C++), desktop GUI weather editors, and online commercial weather-API scrapers / satellite irradiance retrieval models.

---

## 8. Verification, Provenance & License

- **Package & CI**: Published live on `mooncakes.io` at [https://mooncakes.io/docs/shirokawa2778/epw](https://mooncakes.io/docs/shirokawa2778/epw) (`moon add shirokawa2778/epw@0.1.0`); GitHub repository [https://github.com/shirokawa2778/moonbit-epw](https://github.com/shirokawa2778/moonbit-epw); verified green GitHub Actions CI [`Run 52349227080`](https://github.com/shirokawa2778/moonbit-epw/actions/runs/52349227080) on `moonc v1.0.0-rc3`.
- **Tests & Contracts**: `59 / 59` tests × 3 backends (`js`, `wasm-gc`, `native`, `--deny-warn`, incl. `5` [README.mbt.md](README.mbt.md) doc-tests), `33 / 33` CLI subprocess contracts (`tools/ci-consumers.py`), standalone 3-backend `examples/public_consumer/` (`tools/ci-public-consumer.py`), and real archive + `9 / 9` adversarial mutant rejection (`tools/ci-package.py`).
- **Documentation**: [VALIDATION.md](VALIDATION.md), [README.mbt.md](README.mbt.md), [PROPOSAL.md](PROPOSAL.md), [SOURCES.md](SOURCES.md), [NOTICE](NOTICE).
- **License**: Verbatim OSI [Apache License, Version 2.0](LICENSE) (`11,358 B`, LF pinned via `.gitattributes`, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
