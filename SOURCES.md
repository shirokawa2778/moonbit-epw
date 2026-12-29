# Provenance & Licensing Audit (`SOURCES.md`)

Every file, normative equation, and 8,760-hour climate fixture in `moonbit-epw` (`shirokawa2778/epw@0.2.0`) is classified under a strict 3-tier legal provenance model. No proprietary vendor `.epw` files, no copyrighted third-party TMY distributions, no third-party code, and no GPL/LGPL assets are copied or bundled.

## 3-Tier Provenance Table

| Asset / Component | Tier | Provenance & Basis | License / Status |
|---|---|---|---|
| Core MoonBit library (`*.mbt`, `js/*.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/*.mbt`) | **Tier 1: Original Clean-Room Work** | Written from scratch in MoonBit 1.0 (`moonc >= 1.0.0-rc1`) using only `moonbitlang/core` | Apache-2.0 (`LICENSE` verbatim OSI SHA-256 `cfc7749b...`) |
| `examples/temperate_tmy.epw` | **Tier 1: Original Analytical 8,760h Fixture** | Clean-room synthetic full-year (8,760h) temperate mid-latitude continental climate (`40.00°N, -105.25°W, TZ -7, 1655 m`) generated from analytical seasonal/diurnal curves with exact Spencer/NOAA solar radiation closure ($GHI = DHI + DNI\cos\theta_z$) and Magnus-Tetens psychrometrics | Apache-2.0 |
| `examples/hot_arid_tmy.epw` | **Tier 1: Original Analytical 8,760h Fixture** | Clean-room synthetic full-year (8,760h) hot-arid desert climate (`33.43°N, -112.02°W, TZ -7, 339 m`) with high CDD, low RH, high DNI clear-sky solar regime, and exact closure | Apache-2.0 |
| `examples/cold_subarctic_tmy.epw` | **Tier 1: Original Analytical 8,760h Fixture** | Clean-room synthetic full-year (8,760h) cold subarctic climate (`64.82°N, -147.87°W, TZ -9, 138 m`) with extreme HDD, large photoperiod swing, winter snow cover, and exact closure | Apache-2.0 |
| `examples/temperate_future_2050.epw` | **Tier 1: Original Analytical 8,760h Scenario** | Clean-room warming climate scenario (`+2.5 °C` mean dry-bulb shift, elevated cooling degree days, reduced heating degree days, `+3%` solar irradiance) paired with `temperate_tmy.epw` for snapshot `diff` gate verification | Apache-2.0 |
| `examples/defective_audit.epw` | **Tier 1: Original Negative QC Fixture** | Clean-room full-year `.epw` with deliberate daytime solar closure errors, nighttime positive irradiance, dew-point exceeding dry-bulb, out-of-range wind directions, and missing-value bursts to verify fail-closed audit rejection (exit code `3`) | Apache-2.0 |
| `sha256.mbt` constants & test vectors | **Tier 2: Public Domain Specification** | NIST FIPS PUB 180-4 SHA-256 initial hash values, round constants, and standard test vectors (U.S. federal government work, 17 U.S.C. § 105) | Public Domain |
| U.S. DOE EnergyPlus `.epw` 8-header / 35-column format & missing-value sentinels | **Tier 2: Public Domain Technical Documentation** | U.S. Department of Energy EnergyPlus Auxiliary Programs Weather Data Dictionary (U.S. federal government publication, 17 U.S.C. § 105) | Public Domain Specification |
| Solar geometry, POA transposition, psychrometrics, degree-days, wind power density, ASHRAE 55 comfort & design-day formulas | **Tier 3: Factual Interoperability Re-Encoding** | Uncopyrightable physical equations and published scientific formulas: Spencer (1971) / NOAA solar position & ENU azimuth, Liu-Jordan (1960) & Hay-Davies (1980) tilted POA irradiance transposition, Alduchov & Eskridge (1996) Magnus-Tetens saturation vapor pressure, ASHRAE Fundamentals moist-air specific volume/density/enthalpy/wet-bulb balance & climatic percentiles, DOE/NREL wind power density (`0.5 * rho * v^3`), ANSI/ASHRAE 55-2020 adaptive neutral line ($0.31\,t_{\overline{pma}(\text{out})} + 17.8$), and ISO 2533 ISA barometric altitude | Clean-Room Specification Implementation |
| `verification/verify_oracle.py` | **Offline Verification Only (Not Bundled)** | Independent Python 3 + NumPy/SciPy verification script executed strictly offline in local/CI checks; never compiled into or distributed with the MoonBit package | Apache-2.0 script calling external Python/NumPy/SciPy |

## License Integrity Pinning

- `LICENSE` is installed verbatim from the official OSI Apache-2.0 text (`11358` bytes, LF line endings).
- Exact SHA-256 digest: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`.
- `.gitattributes` pins `LICENSE text eol=lf` so cross-platform checkouts never alter line endings or SHA-256.
- Both `tools/verify-package.py` and `verification/verify_oracle.py` assert exact byte-level `LICENSE` SHA-256 matching on every CI run.
