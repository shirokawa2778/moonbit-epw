# moonbit-epw (`moonport/epw`)

Clean-room pure MoonBit 1.0 (`moonc >= 1.0.0-rc1`, verified on `moonc v1.0.0-rc3+59b6157b9`) full-standard **U.S. DOE EnergyPlus Weather (`.epw`)** 8,760-hour climate file codec, physical solar-radiation & psychrometric quality-control auditor, HVAC climatic design-day & ASHRAE 55 thermal-comfort analyzer, and offline SVG/HTML climate visualization engine.

- **Zero third-party runtime dependencies** (only `moonbitlang/core`), **zero C FFI**.
- **3-backend verified parity**: JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) produce identical SHA-256 digests and `< 1e-12` numerical parity across 43,824 hourly climate records.
- **Fail-closed engineering**: 1-based line diagnostics, UTF-8 BOM & CRLF/LF robustness, strict validation of all 8 EPW headers and all 35 hourly columns, zero library `unwrap()`/`panic()`/`Err(_) => ()`, and independent Python 3 + NumPy/SciPy oracle verification (`< 1e-11` across solar closure, psychrometrics, degree-days, design days, wind rose, and comfort hours).

> **Pre-submission namespace notice**: `moonport/epw@0.1.0` and `https://github.com/moonport/moonbit-epw` are local pre-submission placeholders prior to real GitHub / `mooncakes.io` account binding and live publication.

## Core Capabilities

| Module | Public API Highlights | Scope |
|---|---|---|
| `types.mbt` | `EpwDocument`, `EpwRecord`, `EpwError`, `TempUnit`, 18 `is_missing_*` sentinels | All 8 DOE EPW headers, all 35 hourly columns, official missing-value sentinels (`99.9`, `999`, `9999`, `99999`, `999999`, `99`, `0.999`) |
| `parser.mbt` / `writer.mbt` | `parse_epw`, `serialize_epw`, `day_of_year`, `is_leap_year` | Fail-closed zero-copy `StringView` parser (UTF-8 BOM, CRLF/LF, leading-dot `.999`, scientific notation, 8,760h & 8,784h leap years, sub-hourly `records_per_hour`) & lossless canonical serializer |
| `solar_psychro.mbt` | `compute_solar_position`, `solar_position_for_record`, `sat_vapor_pressure_pa`, `rh_from_db_dp`, `dew_point_from_db_rh`, `wet_bulb_temperature_c`, `compute_psychro_state`, `isa_standard_pressure_pa` | Spencer (1971)/NOAA solar declination, EoT & zenith angle; Alduchov-Eskridge (1996) Magnus-Tetens RH; exact ASHRAE adiabatic-saturation wet-bulb solver (`< 1e-13 °C`); ISO 2533 ISA pressure |
| `audit.mbt` | `audit_epw`, `AuditConfig`, `EpwAuditCertificate` | Independent physical QC gate: chronological continuity, leap-year consistency, missing rates, daytime solar closure `|GHI - (DHI + DNI*cos(theta_z))|`, nighttime zero radiation, `T_dp <= T_db`, Magnus-Tetens RH cross-check, wind bounds, ISA pressure sanity, `°C`/`°F` unit invariance (`< 1e-12`), canonical SHA-256 |
| `analytics.mbt` | `compute_hdd_cdd`, `compute_design_days`, `compute_solar_summary`, `compute_wind_rose`, `compute_thermal_comfort`, `diff_epw` | Hourly & daily-mean HDD/CDD (`°C`/`°F`), ASHRAE `0.4%/1.0%/2.0%` cooling DB+MCWB+enthalpy & `99.0%/99.6%` heating DB, monthly/annual GHI/DNI/DHI & peak sun hours, 16-sector Wind Rose, ASHRAE 55-2020 adaptive `80%/90%` comfort + mutually-exclusive 6-zone bioclimatic partition, climate snapshot `diff` gate |
| `viz.mbt` | `render_climate_svg`, `render_wind_rose_svg`, `render_climate_html` | Pure-MoonBit offline SVG (monthly min/mean/max temperature + ASHRAE 55 80% band + GHI/DNI/DHI bars, and 16-sector Polar Wind Rose) and self-contained HTML5 climate datasheet report |
| `sha256.mbt` | `sha256_string_hex`, `sha256_bytes_hex` | Streaming FIPS 180-4 SHA-256 digester for multi-megabyte `.epw` integrity verification |
| `fixtures.mbt` | `fixture_temperate_tmy`, `fixture_hot_arid_tmy`, `fixture_cold_subarctic_tmy`, `fixture_temperate_future_2050`, `fixture_temperate_leap_8784`, `fixture_defective_audit` | 6 clean-room physical 8,760h/8,784h analytical climate generators (5 materialized in `examples/*.epw`) |

## Quick Start (MoonBit Library & Runnable Demos)

Executable API doc-tests live in [README.mbt.md](README.mbt.md) and run automatically under `moon test`:

```bash
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn

# Runnable pure-MoonBit examples
moon run cmd/main --target js
moon run cmd/audit_suite --target wasm-gc
moon run cmd/render_charts --target js > climate.svg
moon run cmd/render_report --target js > climate_report.html
```

## Node.js CLI (`tools/epw.cjs`)

Build the MoonBit JS CJS foreign-library bundle once (`moon build --target js --release --deny-warn`), then run any subcommand (all JSON responses use `"schema": "moonbit.epw.v1"`):

```bash
node tools/epw.cjs inspect examples/temperate_tmy.epw
node tools/epw.cjs summary examples/hot_arid_tmy.epw
node tools/epw.cjs hdd-cdd --hdd-base 18.0 --cdd-base 18.0 --unit c examples/temperate_tmy.epw
node tools/epw.cjs design-days examples/cold_subarctic_tmy.epw
node tools/epw.cjs wind-rose --calm-threshold 0.5 examples/temperate_tmy.epw
node tools/epw.cjs comfort examples/temperate_tmy.epw
node tools/epw.cjs audit examples/temperate_tmy.epw          # exit 0 (certified)
node tools/epw.cjs audit examples/defective_audit.epw        # exit 3 (QC failure)
node tools/epw.cjs diff --max-temp-delta 0.5 examples/temperate_tmy.epw examples/temperate_future_2050.epw  # exit 3
node tools/epw.cjs roundtrip --out out.epw --exclusive examples/temperate_tmy.epw
node tools/epw.cjs render-svg --mode climate --out climate.svg --exclusive examples/temperate_tmy.epw
node tools/epw.cjs render-svg --mode wind-rose --out wind.svg --exclusive examples/hot_arid_tmy.epw
node tools/epw.cjs render-html --out report.html --exclusive examples/temperate_tmy.epw
```

Exit codes are deterministic: `0` (pass/certified/within tolerance), `2` (usage, I/O, invalid UTF-8/UTF-16, `--exclusive` collision, or malformed `.epw`), `3` (QC audit rejected or `diff` gate exceeded).

## Verification, Benchmarks & Documentation

- [VALIDATION.md](VALIDATION.md) — Full test matrix (41 tests × 3 backends), 30-check CLI contract suite, 9-mutant package archive gate, 3-backend Release benchmarks (~99.4 ms / 8,760h EPW on Wasm-GC), and Python 3 + NumPy/SciPy independent oracle results (`max error 2.35e-15` solar closure, `7.11e-15` wet-bulb).
- [README.mbt.md](README.mbt.md) — Executable MoonBit API guide (`5` `mbt check` doc-tests).
- [SOURCES.md](SOURCES.md) & [NOTICE](NOTICE) — 3-tier provenance audit and normative specification attributions.
- [PROPOSAL.md](PROPOSAL.md) — Full 8-section hackathon technical proposal & dated ecosystem overlap analysis.
- [LICENSE](LICENSE) — Verbatim OSI Apache License, Version 2.0 (`11,358 B`, LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
