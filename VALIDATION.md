# Validation & Benchmark Report (`VALIDATION.md`)

All verification gates below were executed locally on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13.9` (`numpy 2.5.1`, `scipy 1.18.1`), and are automated verbatim in [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

## 1. Compiler, Formatting, Interface & 3-Backend Test Suite

| Gate | Command | Result |
|---|---|---|
| Minimum compiler floor | `python tools/check-moonc-version.py` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc1`) |
| Code formatting | `moon fmt --check` | **PASS** (zero formatting drift) |
| Frozen public API snapshot | `moon info --target wasm-gc` + `git diff --exit-code -- '*.mbti'` | **PASS** (`// Generated file, DON'T EDIT IT`, zero drift) |
| Static type & warning check | `moon check --target all --deny-warn` | **PASS** (0 warnings, 0 errors across all packages) |
| Library hygiene audit | Scan non-test `.mbt` for `.unwrap()`, `panic()`, `abort()`, `todo()`, `Err(_) => ()` | **PASS** (**0** occurrences across root, `js/`, `cmd/*`, `examples/public_consumer/`) |
| JS test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target js --deny-warn` | **41 / 41 PASS** |
| Wasm-GC test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target wasm-gc --deny-warn` | **41 / 41 PASS** |
| Native test suite (incl. 5 `README.mbt.md` doc-tests) | `moon test --target native --deny-warn` | **41 / 41 PASS** |
| 3-backend Release builds | `moon build --target {js,wasm-gc,native} --release --deny-warn` | **PASS** (all 3 targets) |

## 2. Measured Release End-to-End Performance (`tools/bench_perf.py`)

Workload: Release build of `cmd/audit_suite` executing **5 full-year EPW climate files** (`temperate_tmy`, `hot_arid_tmy`, `cold_subarctic_tmy`, `temperate_future_2050`, `temperate_leap_8784` = **43,824 hourly 35-column records**, ~7.8 MB text) end-to-end: canonical `.epw` serialization → fail-closed parsing → Spencer/NOAA solar zenith & closure QC → ASHRAE wet-bulb psychrometrics → HDD/CDD → ASHRAE climatic design days → 16-sector wind rose → ASHRAE 55 thermal comfort → streaming FIPS 180-4 SHA-256. Measured with 1 warmup run + **5 timed runs (median)** on Windows x64 (`moonc v1.0.0-rc3+59b6157b9`):

| Backend | 5-File Total Median (43,824 hrs) | 5-File Min | Amortized per 8,760h EPW | Throughput |
|---|---:|---:|---:|---:|
| **Wasm-GC** (`moonrun`) | **497.00 ms** | 484.97 ms | **~99.40 ms / EPW** | ~88,177 records/s |
| **Native** (MSVC/C Release) | **638.97 ms** | 615.07 ms | **~127.79 ms / EPW** | ~68,585 records/s |
| **JavaScript** (Node `v24.18.0`) | **1108.58 ms** | 1075.63 ms | **~221.72 ms / EPW** | ~39,532 records/s |

## 3. Independent Python 3 + NumPy/SciPy Oracle (`verification/verify_oracle.py`)

External Python 3 + NumPy `2.5.1` + SciPy `1.18.1` (`scipy.optimize.brentq` & `numpy.quantile(..., method="linear")`) independently parses the materialized 8,760-hour `.epw` files in `examples/` and cross-validates every physical and statistical output against the MoonBit engine:

| Verification Target | Metric | Max Observed Error vs Python/NumPy/SciPy | Gate Threshold | Status |
|---|---|---:|---:|---|
| `temperate_tmy.epw` (8,760h) | Solar closure RMSE & max, Magnus RH, SciPy `brentq` MCWB, HDD/CDD | `6.97e-16` closure / `1.46e-16` RH / `7.11e-15` MCWB / `4.55e-13` DD | `< 1e-10` | **PASS** |
| `hot_arid_tmy.epw` (8,760h) | Solar closure, Magnus RH, SciPy MCWB, HDD/CDD | `2.35e-15` closure / `1.73e-17` RH / `3.55e-15` MCWB / `4.55e-13` DD | `< 1e-10` | **PASS** |
| `cold_subarctic_tmy.epw` (8,760h) | Solar closure, Magnus RH, SciPy MCWB, HDD/CDD | `6.70e-16` closure / `9.02e-17` RH / `0.00e+00` MCWB / `9.09e-13` DD | `< 1e-10` | **PASS** |
| `temperate_future_2050.epw` (8,760h) | Solar closure, Magnus RH, SciPy MCWB, HDD/CDD | `1.17e-15` closure / `1.04e-17` RH / `0.00e+00` MCWB / `1.82e-12` DD | `< 1e-10` | **PASS** |
| Temperature Unit Invariance (`°C` vs `°F`) | `|delta_f_to_c(DD_F) - DD_C| / DD_C` | `<= 1.74e-15` across all 5 climates | `< 1e-12` | **PASS** |
| 16-Sector Wind Rose & ASHRAE 55 Comfort | Sector bin counts, calm count, 80%/90% comfort hours, 6-zone sum | Exact integer match & `< 1e-11` speed | Exact / `< 1e-11` | **PASS** |
| `defective_audit.epw` | Fail-closed QC audit rejection | Exit code `3`, `certified=false`, 6 violations caught | Exit `3` | **PASS** |
| Climate Snapshot `diff` (TMY vs 2050) | Mean temp delta `+2.5011 °C` vs NumPy | `< 1e-12`, exit code `3` on `0.5 °C` gate | `< 1e-12` | **PASS** |
| 3-Backend Cross-Parity (`cmd/audit_suite`) | `js` vs `wasm-gc` vs `native` on 43,824 hourly records | Exact SHA-256 & `< 1e-12` float parity | Exact / `< 1e-12` | **PASS** |
| Verbatim OSI Apache-2.0 `LICENSE` | Exact SHA-256 digest (`11,358 B`, LF) | `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` | Exact match | **PASS** |

## 4. Consumer Contracts, Standalone Public Package & 9-Mutant Archive Gate

| Gate | Script | Scope & Result |
|---|---|---|
| Node.js CLI Contract Suite | `python tools/ci-consumers.py` | **30 / 30 PASS** — `--help`, all 11 subcommands, `°C`/`°F` unit invariance, `--out --exclusive` atomic hard-link & collision exit `2`, UTF-8 BOM+CRLF `--stdin`/`-`, non-ASCII/space paths, cross-CWD invocation, fail-closed UTF-16/bad-UTF-8/bad-coord/truncated-row exit `2`, defective audit & warming diff exit `3` |
| Standalone External Consumer | `python tools/ci-public-consumer.py` | **PASS on `js`, `wasm-gc`, `native`** — isolated `moon work` build of `examples/public_consumer/` importing `moonport/epw@0.1.0`; identical SHA-256 (`63c2ea394053d5ef...`), `1848.85 kWh/m²` GHI, `3056.95` HDD, `30,232 B` offline HTML report |
| Mooncakes Package & Mutant Gate | `moon package --list` + `python tools/ci-package.py` | **PASS (real archive + 9 / 9 mutants rejected)** — verifies `moonport-epw-0.1.0.zip`, exact OSI `LICENSE` SHA-256, `NOTICE`, all MoonBit sources & 5 `.epw` fixtures; rejects missing README, altered LICENSE, missing NOTICE, leaked credentials, `_build/` leak, path traversal, missing `parser.mbt`, stale `audit.mbt`, extra untracked source |
