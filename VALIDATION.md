# Validation & Benchmark Report (`VALIDATION.md`)

All verification gates below were executed locally on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13.9` (`numpy 2.5.1`, `scipy 1.18.1`), and are automated verbatim in [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

## 1. Compiler, Formatting, Interface & 3-Backend Test Suite

| Gate | Command | Result |
|---|---|---|
| Minimum compiler floor | `python tools/check-moonc-version.py` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc1`) |
| Code formatting | `moon fmt --check` | **PASS** (zero formatting drift) |
| Frozen public API snapshot | `moon info --target wasm-gc` + `git diff --exit-code -- '*.mbti'` | **PASS** (`// Generated file, DON'T EDIT IT`, zero drift) |
| Static type & warning check | `moon check --target all --deny-warn` | **PASS** (0 warnings, 0 errors across all packages) |
| Library hygiene audit | Scan non-test `.mbt` for `.unwrap()`, `panic()`, `abort()`, `todo()`, `Err(_) => ()`, `_ => ()` | **PASS** (**0** occurrences across root, `js/`, `cmd/*`, `examples/public_consumer/`) |
| JS test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target js --deny-warn` | **59 / 59 PASS** |
| Wasm-GC test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target wasm-gc --deny-warn` | **59 / 59 PASS** |
| Native test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target native --deny-warn` | **59 / 59 PASS** |
| 3-backend Release builds | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 3 targets) |

## 2. Measured Release End-to-End Performance (`tools/bench_perf.py`)

Workload: Release build of `cmd/audit_suite` executing **7 full-year EPW climate files** (`temperate_tmy`, `hot_arid_tmy`, `cold_subarctic_tmy`, `temperate_future_2050`, `temperate_leap_8784`, `southern_temperate_tmy` Sydney, `arctic_polar_tmy` Tromsø = **61,344 hourly 35-column records**, ~10.9 MB text) end-to-end: canonical `.epw` serialization → fail-closed parsing → Spencer/NOAA solar zenith, closure & clearness index $k_t$ QC → ASHRAE wet-bulb psychrometrics → HDD/CDD/HDH/CDH → ASHRAE enthalpy sensible/latent cooling load hours → ASHRAE design days → 16-sector wind rose → ASHRAE 55 thermal comfort → streaming FIPS 180-4 SHA-256. Measured with 1 warmup run + **5 timed runs (median)** on Windows x64 (`moonc v1.0.0-rc3+59b6157b9`):

| Backend | 7-Climate Total Median (61,344 hrs) | 7-Climate Min | Amortized per 8,760h EPW | Throughput |
|---|---:|---:|---:|---:|
| **Wasm-GC** (`moonrun`) | **630.49 ms** | 624.27 ms | **~90.07 ms / EPW** | ~97,296 records/s |
| **Native** (Release) | **852.80 ms** | 825.68 ms | **~121.83 ms / EPW** | ~71,932 records/s |
| **JavaScript** (Node `v24.18.0`) | **1358.01 ms** | 1258.75 ms | **~194.00 ms / EPW** | ~45,172 records/s |

## 3. Independent Python 3 + NumPy/SciPy Oracle (`verification/verify_oracle.py`)

External Python 3 + NumPy `2.5.1` + SciPy `1.18.1` (`scipy.optimize.brentq` & `numpy.quantile(..., method="linear")`) independently parses all 7 full-year climates (4 materialized in `examples/` + Southern Hemisphere Sydney, Arctic Polar Tromsø, and 8,784h leap year) and cross-validates every physical and statistical output against the MoonBit engine:

| Verification Target | Metric | Max Observed Error vs Python/NumPy/SciPy | Gate Threshold | Status |
|---|---|---:|---:|---|
| `temperate_tmy.epw` (8,760h) | Closure / `k_t` / RH / SciPy MCWB / Enthalpy | `6.97e-16` / `0.00e+00` / `1.46e-16` / `7.11e-15` / `5.17e-16` | `< 1e-10` | **PASS** |
| `hot_arid_tmy.epw` (8,760h) | Closure / `k_t` / RH / SciPy MCWB / Enthalpy | `2.35e-15` / `0.00e+00` / `1.73e-17` / `3.55e-15` / `3.93e-16` | `< 1e-10` | **PASS** |
| `cold_subarctic_tmy.epw` (8,760h) | Closure / `k_t` / RH / SciPy MCWB / Enthalpy | `6.70e-16` / `0.00e+00` / `9.02e-17` / `0.00e+00` / `1.98e-16` | `< 1e-10` | **PASS** |
| `temperate_future_2050.epw` (8,760h) | Closure / `k_t` / RH / SciPy MCWB / Enthalpy | `1.17e-15` / `0.00e+00` / `1.04e-17` / `0.00e+00` / `7.95e-16` | `< 1e-10` | **PASS** |
| `southern_temperate_tmy` (Sydney `-33.87°S`, 8,760h) | Closure / `k_t` / RH / SciPy MCWB / Enthalpy | `4.27e-16` / `0.00e+00` / `4.86e-17` / `3.55e-15` / `5.31e-16` | `< 1e-10` | **PASS** |
| `arctic_polar_tmy` (Tromsø `+69.65°N`, 8,760h) | Polar day 24h & night 0h, Closure / `k_t` / RH / MCWB / Enthalpy | `1.65e-15` / `0.00e+00` / `2.39e-16` / `7.11e-15` / `1.57e-16` | `< 1e-10` | **PASS** |
| `temperate_leap_8784` (Leap 2024, 8,784h) | Feb 29 24h, Closure / `k_t` / RH / MCWB / Enthalpy | `0.00e+00` / `0.00e+00` / `1.14e-16` / `7.11e-15` / `9.38e-16` | `< 1e-10` | **PASS** |
| Temperature Unit Invariance (`°C` vs `°F`) | HDD/CDD & HDH/CDH relative scaling error | `<= 1.74e-15` across all climates | `< 1e-12` | **PASS** |
| 16-Sector Wind Rose & ASHRAE 55 Comfort | Sector bin counts, calm count, 80%/90% comfort hours, 6-zone sum | Exact integer match & `< 1e-11` speed | Exact / `< 1e-11` | **PASS** |
| `defective_audit.epw` | Fail-closed QC audit rejection | Exit code `3`, `certified=false`, 6 violations caught | Exit `3` | **PASS** |
| Climate Snapshot `diff` (TMY vs 2050) | Mean temp delta `+2.5011 °C` vs NumPy | `< 1e-12`, exit code `3` on `0.5 °C` gate | `< 1e-12` | **PASS** |
| 3-Backend Cross-Parity (`cmd/audit_suite`) | `js` vs `wasm-gc` vs `native` on 61,344 hourly records | Exact SHA-256 & `< 1e-12` float parity | Exact / `< 1e-12` | **PASS** |
| Verbatim OSI Apache-2.0 `LICENSE` | Exact SHA-256 digest (`11,358 B`, LF) | `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` | Exact match | **PASS** |

## 4. Consumer Contracts, Standalone Public Package & 9-Mutant Archive Gate

| Gate | Script | Scope & Result |
|---|---|---|
| Node.js CLI Contract Suite | `python tools/ci-consumers.py` | **33 / 33 PASS** — `--help`, all 11 subcommands, `°C`/`°F` unit invariance, HDH/CDH & `enthalpy_loads`, `--max-kt` rejection exit `3`, UTF-16 LE BOM & UTF-16 BE BOM + CRLF SHA-256 invariance, `--out --exclusive` atomic hard-link & collision exit `2`, UTF-8 BOM+CRLF `--stdin`/`-`, non-ASCII/space paths, cross-CWD invocation, fail-closed odd-UTF-16/bad-UTF-8/NUL/bad-coord/truncated-row exit `2`, defective audit & warming diff exit `3` |
| Standalone External Consumer | `python tools/ci-public-consumer.py` | **PASS on `js`, `wasm-gc`, `native`** — isolated `moon work` build of `examples/public_consumer/` importing `shirokawa2778/epw@0.1.0`; verifies `parse_epw_bytes` UTF-16 LE BOM parity (`utf16_ok=true`), `max_kt`, `annual_hdh`, `enthalpy_cooling_hours`, identical SHA-256 (`c72e4e852b25558c...`), `1848.85 kWh/m²` GHI, `3056.95` HDD, and `30,274 B` offline HTML report |
| Mooncakes Package & Mutant Gate | `moon package --list` + `python tools/ci-package.py` | **PASS (real archive + 9 / 9 mutants rejected)** — verifies `shirokawa2778-epw-0.1.0.zip`, exact OSI `LICENSE` SHA-256, `NOTICE`, `PROPOSAL.md`, `tools/bench_perf.py`, all MoonBit sources & 5 `.epw` fixtures; rejects missing README, altered LICENSE, missing NOTICE, leaked credentials, `_build/` leak, path traversal, missing `parser.mbt`, stale `audit.mbt`, extra untracked source |
