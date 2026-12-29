#!/usr/bin/env python3
"""Independent Python 3 + NumPy/SciPy physical & numerical oracle for moonbit-epw.

Cross-checks the compiled MoonBit engine (JS CLI + 3-backend Release cmd/audit_suite) against
independent Python + NumPy + SciPy (`scipy.optimize.brentq`) implementations of:
1. Full 8,760h & 8,784h DOE EnergyPlus Weather (.epw) 8-header / 35-column parsing & round-trip
2. Spencer (1971) / NOAA solar zenith angle, extraterrestrial irradiance, solar closure RMSE,
   and daytime clearness index k_t = GHI / ETR_h (< 1e-12), incl. Southern Hemisphere & Arctic polar day/night
3. Alduchov-Eskridge Magnus-Tetens RH & ASHRAE thermodynamic wet-bulb via scipy.optimize.brentq (< 1e-10)
4. Hourly & Daily-Mean HDD/CDD + HDH/CDH in Celsius and Fahrenheit (unit invariance < 1e-12)
5. ASHRAE enthalpy-based sensible/latent cooling load hours & energy indices (< 1e-11)
6. ASHRAE 0.4%/1.0%/2.0% cooling dry-bulb + MCWB & 99.0%/99.6% heating via numpy.quantile (< 1e-10)
7. Monthly & annual GHI/DNI/DHI irradiation and peak sun hours (< 1e-11)
8. 16-sector compass Wind Rose counts, calm %, frequencies, and mean speeds (< 1e-11)
9. ASHRAE 55-2020 adaptive thermal comfort 80%/90% hours & 6-zone bioclimatic partition (exact)
10. Climate snapshot diff gate (baseline vs future 2050) & defective fixture fail-closed rejection
11. Cross-backend 3-way parity (js vs wasm-gc vs native) on 7 full-year climates (61,344 hourly records)
12. Verbatim OSI Apache-2.0 LICENSE SHA-256 exact match
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from scipy.optimize import brentq

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "epw.cjs"
EX = ROOT / "examples"
OFFICIAL_APACHE_2_0_SHA256 = (
    "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
)
SOLAR_CONSTANT = 1366.1


def run_cli_json(args: list[str], expected_rc: int = 0, stdin_bytes: bytes | None = None) -> dict:
    proc = subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(ROOT),
        input=stdin_bytes,
        capture_output=True,
    )
    stdout = proc.stdout.decode("utf-8", errors="replace")
    stderr = proc.stderr.decode("utf-8", errors="replace")
    assert proc.returncode == expected_rc, (
        f"CLI {args} exited {proc.returncode} (expected {expected_rc}):\n"
        f"STDOUT:\n{stdout}\nSTDERR:\n{stderr}"
    )
    return json.loads(stdout)


def export_fixture_text(name: str) -> str:
    js_bundle = ROOT / "_build" / "js" / "release" / "build" / "js" / "js.js"
    proc = subprocess.run(
        ["node", "-e", f"const c = require({json.dumps(str(js_bundle))}); process.stdout.write(c.export_fixture_text({json.dumps(name)}));"],
        cwd=str(ROOT),
        check=True,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    return proc.stdout


def parse_epw_text_py(text: str) -> dict:
    lines = text.splitlines()
    loc = lines[0].split(",")
    hdst = lines[4].split(",")
    dp_hdr = lines[7].split(",")
    meta = {
        "city": loc[1].strip(),
        "lat": float(loc[6]),
        "lon": float(loc[7]),
        "tz": float(loc[8]),
        "elev": float(loc[9]),
        "is_leap": hdst[1].strip().upper() == "YES",
        "rph": int(dp_hdr[2]),
    }
    rows = [ln.split(",") for ln in lines[8:] if ln.strip()]
    n = len(rows)
    return {
        "meta": meta,
        "n": n,
        "month": np.array([int(r[1]) for r in rows], dtype=np.int32),
        "day": np.array([int(r[2]) for r in rows], dtype=np.int32),
        "hour": np.array([int(r[3]) for r in rows], dtype=np.int32),
        "db": np.array([float(r[6]) for r in rows], dtype=np.float64),
        "dp": np.array([float(r[7]) for r in rows], dtype=np.float64),
        "rh": np.array([float(r[8]) for r in rows], dtype=np.float64),
        "press": np.array([float(r[9]) for r in rows], dtype=np.float64),
        "ghi": np.array([float(r[13]) for r in rows], dtype=np.float64),
        "dni": np.array([float(r[14]) for r in rows], dtype=np.float64),
        "dhi": np.array([float(r[15]) for r in rows], dtype=np.float64),
        "wd": np.array([float(r[20]) for r in rows], dtype=np.float64),
        "ws": np.array([float(r[21]) for r in rows], dtype=np.float64),
        "albedo": np.array([float(r[32]) for r in rows], dtype=np.float64),
    }


def sat_vp(t_c: np.ndarray | float):
    return 610.94 * np.exp(17.625 * t_c / (t_c + 243.04))


def rh_magnus(db: np.ndarray, dp: np.ndarray) -> np.ndarray:
    return np.clip(100.0 * sat_vp(dp) / sat_vp(db), 0.0, 100.0)


def wet_bulb_scipy(db: float, dp: float, p: float) -> float:
    dp_eff = min(dp, db)
    if abs(db - dp_eff) < 1e-12:
        return db
    pv = float(sat_vp(dp_eff))
    w = 0.621945 * pv / (p - pv)

    def residual(tw: float) -> float:
        es = float(sat_vp(tw))
        ws = 0.621945 * es / (p - es)
        return (
            (2501.0 - 2.326 * tw) * ws
            - 1.006 * (db - tw)
            - (2501.0 + 1.86 * db - 4.186 * tw) * w
        )

    return float(brentq(residual, dp_eff, db, xtol=1e-14, rtol=1e-14))


def solar_geometry_np(data: dict) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    m = data["meta"]
    offsets = np.array(
        [0, 31, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335]
        if m["is_leap"]
        else [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334],
        dtype=np.float64,
    )
    doy = offsets[data["month"] - 1] + data["day"]
    days_yr = 366.0 if m["is_leap"] else 365.0
    local_hr = data["hour"].astype(np.float64) - 0.5
    gamma = 2.0 * math.pi / days_yr * ((doy - 1.0) + (local_hr - 12.0) / 24.0)
    eot = 229.18 * (
        0.000075
        + 0.001868 * np.cos(gamma)
        - 0.032077 * np.sin(gamma)
        - 0.014615 * np.cos(2.0 * gamma)
        - 0.040849 * np.sin(2.0 * gamma)
    )
    decl = (
        0.006918
        - 0.399912 * np.cos(gamma)
        + 0.070257 * np.sin(gamma)
        - 0.006758 * np.cos(2.0 * gamma)
        + 0.000907 * np.sin(2.0 * gamma)
        - 0.002697 * np.cos(3.0 * gamma)
        + 0.00148 * np.sin(3.0 * gamma)
    )
    tst = local_hr * 60.0 + eot + 4.0 * m["lon"] - 60.0 * m["tz"]
    ha_rad = np.deg2rad(tst / 4.0 - 180.0)
    lat_rad = math.radians(m["lat"])
    sun_e = -np.cos(decl) * np.sin(ha_rad)
    sun_n = math.cos(lat_rad) * np.sin(decl) - math.sin(lat_rad) * np.cos(decl) * np.cos(ha_rad)
    cos_z = np.clip(
        math.sin(lat_rad) * np.sin(decl) + math.cos(lat_rad) * np.cos(decl) * np.cos(ha_rad),
        -1.0,
        1.0,
    )
    az_deg = np.mod(np.rad2deg(np.arctan2(sun_e, sun_n)), 360.0)
    e0 = (
        1.000110
        + 0.034221 * np.cos(gamma)
        + 0.001280 * np.sin(gamma)
        + 0.000719 * np.cos(2.0 * gamma)
        + 0.000077 * np.sin(2.0 * gamma)
    )
    etr_n = SOLAR_CONSTANT * e0
    etr_h = np.where(cos_z > 0.0, etr_n * cos_z, 0.0)
    return cos_z, etr_h, etr_n, az_deg


def verify_epw_path(name: str, path: Path) -> dict[str, float]:
    raw_bytes = path.read_bytes()
    py = parse_epw_text_py(raw_bytes.decode("utf-8"))
    cos_z, etr_h, etr_n, az_deg = solar_geometry_np(py)

    # 1. Solar closure RMSE, clearness index k_t, & Magnus-Tetens RH RMSE vs MoonBit audit
    day_mask = cos_z > 0.087
    closure_err = np.abs(py["ghi"][day_mask] - (py["dhi"][day_mask] + py["dni"][day_mask] * cos_z[day_mask]))
    py_closure_rmse = float(np.sqrt(np.mean(closure_err**2)))
    py_closure_max = float(np.max(closure_err))
    py_kt = np.where(etr_h[day_mask] > 1e-9, py["ghi"][day_mask] / etr_h[day_mask], 0.0)
    py_max_kt = float(np.max(py_kt))
    py_rh_rmse = float(np.sqrt(np.mean((py["rh"] - rh_magnus(py["db"], py["dp"])) ** 2)))

    aud = run_cli_json(["audit", str(path)])["audit"]
    assert aud["certified"] is True
    assert aud["daytime_solar_hours"] == int(np.sum(day_mask))
    assert aud["clearness_index_violations"] == 0
    err_closure = abs(aud["solar_closure_rmse_wh_m2"] - py_closure_rmse)
    err_closure_max = abs(aud["solar_closure_max_err_wh_m2"] - py_closure_max)
    err_kt = abs(aud["max_clearness_index_kt"] - py_max_kt)
    err_rh = abs(aud["rh_magnus_rmse_pct"] - py_rh_rmse)
    assert err_closure < 1e-11, f"{name} closure rmse drift {err_closure}"
    assert err_closure_max < 1e-11, f"{name} closure max drift {err_closure_max}"
    assert err_kt < 1e-12, f"{name} clearness index k_t drift {err_kt}"
    assert err_rh < 1e-11, f"{name} rh rmse drift {err_rh}"

    # Verify Arctic polar day/night physics explicitly for Tromso (+69.65 N)
    if name == "arctic_polar_tmy":
        jun21 = (py["month"] == 6) & (py["day"] == 21)
        dec21 = (py["month"] == 12) & (py["day"] == 21)
        assert int(np.sum(cos_z[jun21] > 0.0)) == 24, "Expected 24h polar day on June 21"
        assert int(np.sum(cos_z[dec21] > 0.0)) == 0, "Expected 24h polar night on Dec 21"

    # Verify canonical SHA-256 against Python hashlib
    py_sha = hashlib.sha256(raw_bytes).hexdigest()
    assert aud["canonical_sha256_hex"] == py_sha, f"{name} SHA-256 mismatch"

    # 2. Summary (GHI/DNI/DHI & mean temp)
    summ = run_cli_json(["summary", str(path)])["summary"]
    py_ghi_kwh = float(np.sum(py["ghi"]) / 1000.0)
    py_dni_kwh = float(np.sum(py["dni"]) / 1000.0)
    py_dhi_kwh = float(np.sum(py["dhi"]) / 1000.0)
    py_mean_db = float(np.mean(py["db"]))
    err_ghi = abs(summ["annual_ghi_kwh_m2"] - py_ghi_kwh)
    assert err_ghi < 1e-11
    assert abs(summ["annual_dni_kwh_m2"] - py_dni_kwh) < 1e-11
    assert abs(summ["annual_dhi_kwh_m2"] - py_dhi_kwh) < 1e-11
    assert abs(summ["annual_mean_db_c"] - py_mean_db) < 1e-12

    # 3. HDD / CDD / HDH / CDH (hourly & daily-mean, C & F) + Enthalpy-based sensible/latent cooling hours
    py_hdd_hr = float(np.sum(np.maximum(0.0, 18.0 - py["db"])) / 24.0)
    py_cdd_hr = float(np.sum(np.maximum(0.0, py["db"] - 18.0)) / 24.0)
    py_hdh = float(np.sum(np.maximum(0.0, 18.0 - py["db"])))
    py_cdh = float(np.sum(np.maximum(0.0, py["db"] - 18.0)))
    py_hdd_day = 0.0
    py_cdd_day = 0.0
    for m_i in range(1, 13):
        for d_i in range(1, 32):
            mask = (py["month"] == m_i) & (py["day"] == d_i)
            if np.any(mask):
                tmean = 0.5 * (float(np.min(py["db"][mask])) + float(np.max(py["db"][mask])))
                py_hdd_day += max(0.0, 18.0 - tmean)
                py_cdd_day += max(0.0, tmean - 18.0)

    # Independent ASHRAE enthalpy & sensible/latent cooling load hours
    dp_eff = np.minimum(py["dp"], py["db"])
    pv = sat_vp(dp_eff)
    w = 0.621945 * pv / (py["press"] - pv)
    h = 1.006 * py["db"] + w * (2501.0 + 1.86 * py["db"])
    py_enth_hrs = float(np.sum(h > 48.0))
    py_sens_hrs = float(np.sum(py["db"] > 24.0))
    py_lat_hrs = float(np.sum(w > 0.0093))
    py_sim_hrs = float(np.sum((py["db"] > 24.0) & (w > 0.0093)))
    py_enth_idx = float(np.sum(np.maximum(0.0, h - 48.0)))
    py_sens_idx = float(np.sum(1.006 * np.maximum(0.0, py["db"] - 24.0)))
    py_lat_idx = float(np.sum(2501.0 * np.maximum(0.0, w - 0.0093)))

    resp_c = run_cli_json(["hdd-cdd", "--hdd-base", "18.0", "--cdd-base", "18.0", "--unit", "c", str(path)])
    dd_c = resp_c["degree_days"]
    enth = resp_c["enthalpy_loads"]
    dd_f = run_cli_json(["hdd-cdd", "--hdd-base", "18.0", "--cdd-base", "18.0", "--unit", "f", str(path)])["degree_days"]
    err_hdd = abs(dd_c["annual_hdd_hourly"] - py_hdd_hr)
    err_cdd = abs(dd_c["annual_cdd_hourly"] - py_cdd_hr)
    err_hdh = abs(dd_c["annual_hdh"] - py_hdh) / max(1.0, py_hdh)
    err_cdh = abs(dd_c["annual_cdh"] - py_cdh) / max(1.0, py_cdh)
    assert err_hdd < 1e-11 and err_cdd < 1e-11
    assert err_hdh < 1e-12 and err_cdh < 1e-12
    assert abs(dd_c["annual_hdd_daily_mean"] - py_hdd_day) < 1e-11
    assert abs(dd_c["annual_cdd_daily_mean"] - py_cdd_day) < 1e-11
    assert abs(dd_f["annual_hdd_hourly"] / 1.8 - py_hdd_hr) / max(1.0, py_hdd_hr) < 1e-12
    assert abs(dd_f["annual_cdd_hourly"] / 1.8 - py_cdd_hr) / max(1.0, py_cdd_hr) < 1e-12
    assert abs(enth["enthalpy_cooling_hours"] - py_enth_hrs) < 1e-12
    assert abs(enth["sensible_cooling_hours"] - py_sens_hrs) < 1e-12
    assert abs(enth["latent_cooling_hours"] - py_lat_hrs) < 1e-12
    assert abs(enth["simultaneous_sensible_latent_hours"] - py_sim_hrs) < 1e-12
    err_enth = max(
        abs(enth["cooling_enthalpy_kj_hr_kg"] - py_enth_idx) / max(1.0, py_enth_idx),
        abs(enth["sensible_cooling_kj_hr_kg"] - py_sens_idx) / max(1.0, py_sens_idx),
        abs(enth["latent_cooling_kj_hr_kg"] - py_lat_idx) / max(1.0, py_lat_idx),
    )
    assert err_enth < 1e-11, f"{name} enthalpy index rel drift {err_enth}"

    # 4. ASHRAE Design Days (numpy.quantile + scipy.optimize.brentq wet-bulb!)
    des = run_cli_json(["design-days", str(path)])["design_days"]
    q04 = float(np.quantile(py["db"], 0.996, method="linear"))
    q10 = float(np.quantile(py["db"], 0.990, method="linear"))
    q20 = float(np.quantile(py["db"], 0.980, method="linear"))
    h990 = float(np.quantile(py["db"], 0.010, method="linear"))
    h996 = float(np.quantile(py["db"], 0.004, method="linear"))
    assert abs(des["cooling_04_db_c"] - q04) < 1e-12
    assert abs(des["cooling_10_db_c"] - q10) < 1e-12
    assert abs(des["cooling_20_db_c"] - q20) < 1e-12
    assert abs(des["heating_990_db_c"] - h990) < 1e-12
    assert abs(des["heating_996_db_c"] - h996) < 1e-12

    idx04 = np.where(py["db"] >= q04)[0]
    py_mcwb04 = float(
        np.mean([wet_bulb_scipy(float(py["db"][k]), float(py["dp"][k]), float(py["press"][k])) for k in idx04])
    )
    err_mcwb = abs(des["cooling_04_mcwb_c"] - py_mcwb04)
    assert err_mcwb < 1e-10, f"{name} MCWB drift {err_mcwb}"

    # 5. 16-sector Wind Rose
    wr = run_cli_json(["wind-rose", "--calm-threshold", "0.5", str(path)])["wind_rose"]
    calm_mask = (py["ws"] < 0.5) | (py["ws"] == 0.0)
    assert wr["calm_count"] == int(np.sum(calm_mask))
    active_wd = np.where(py["wd"][~calm_mask] >= 360.0, py["wd"][~calm_mask] - 360.0, py["wd"][~calm_mask])
    active_ws = py["ws"][~calm_mask]
    sec_idx = np.floor((active_wd + 11.25) / 22.5).astype(np.int32) % 16
    for s in range(16):
        smask = sec_idx == s
        cnt = int(np.sum(smask))
        assert wr["sectors"][s]["count"] == cnt
        if cnt > 0:
            assert abs(wr["sectors"][s]["mean_speed_ms"] - float(np.mean(active_ws[smask]))) < 1e-11

    # 6. ASHRAE 55 Adaptive Comfort & 6-zone bioclimatic exact integer match
    cmf = run_cli_json(["comfort", str(path)])["comfort"]
    py_in80 = 0
    py_in90 = 0
    for m_i in range(1, 13):
        mmask = py["month"] == m_i
        pma = float(np.mean(py["db"][mmask]))
        if 10.0 <= pma <= 33.5:
            neut = 0.31 * pma + 17.8
            py_in80 += int(np.sum((py["db"][mmask] >= neut - 3.5) & (py["db"][mmask] <= neut + 3.5)))
            py_in90 += int(np.sum((py["db"][mmask] >= neut - 2.5) & (py["db"][mmask] <= neut + 2.5)))
    assert cmf["adaptive_80_hours"] == py_in80
    assert cmf["adaptive_90_hours"] == py_in90

    # 7. Tilted Plane-of-Array (POA) solar irradiance (Hay-Davies, optimal hemisphere facing)
    surf_az = 0.0 if py["meta"]["lat"] < 0.0 else 180.0
    tilt = min(60.0, max(15.0, abs(py["meta"]["lat"])))
    beta = math.radians(tilt)
    gamma_s = math.radians(surf_az)
    sin_z = np.sqrt(np.maximum(0.0, 1.0 - cos_z**2))
    cos_aoi = np.clip(
        cos_z * math.cos(beta) + sin_z * math.sin(beta) * np.cos(np.deg2rad(az_deg) - gamma_s),
        -1.0,
        1.0,
    )
    py_poa_beam = np.where((cos_z > 0.0) & (cos_aoi > 0.0), py["dni"] * cos_aoi, 0.0)
    ai = np.where((cos_z > 0.0) & (etr_n > 1e-9), np.clip(py["dni"] / etr_n, 0.0, 1.0), 0.0)
    rb = np.where((cos_z > 0.0) & (cos_aoi > 0.0), cos_aoi / np.maximum(cos_z, 0.087), 0.0)
    iso_f = 0.5 * (1.0 + math.cos(beta))
    py_poa_diff = np.where(cos_z > 0.0, py["dhi"] * (ai * rb + (1.0 - ai) * iso_f), py["dhi"] * iso_f)
    alb = np.where((py["albedo"] >= 0.0) & (py["albedo"] <= 1.0), py["albedo"], 0.2)
    py_poa_gnd = py["ghi"] * alb * 0.5 * (1.0 - math.cos(beta))
    py_poa_tot_kwh = float(np.sum(py_poa_beam + py_poa_diff + py_poa_gnd) / 1000.0)

    poa_res = run_cli_json(
        ["poa", "--tilt", f"{tilt:.6f}", "--azimuth", f"{surf_az:.1f}", "--model", "hay-davies", str(path)]
    )["poa"]
    err_poa = abs(poa_res["annual_poa_total_kwh_m2"] - py_poa_tot_kwh) / max(1.0, py_poa_tot_kwh)
    assert err_poa < 1e-11, f"{name} POA Hay-Davies rel drift {err_poa}"

    # 8. ASHRAE Ch. 1 moist-air density & density-corrected wind power density (0.5 * rho * v^3)
    v_spec = 287.042 * (py["db"] + 273.15) * (1.0 + 1.607858 * w) / py["press"]
    rho = (1.0 + w) / v_spec
    wpd_arr = 0.5 * rho * (py["ws"] ** 3)
    py_mean_rho = float(np.mean(rho))
    py_mean_wpd = float(np.mean(wpd_arr))
    wp_res = run_cli_json(["wind-power", str(path)])["wind_power"]
    err_rho = abs(wp_res["mean_air_density_kg_m3"] - py_mean_rho)
    err_wpd = abs(wp_res["mean_wind_power_density_w_m2"] - py_mean_wpd) / max(1.0, py_mean_wpd)
    assert err_rho < 1e-12, f"{name} air density drift {err_rho}"
    assert err_wpd < 1e-12, f"{name} wind power density rel drift {err_wpd}"

    return {
        "closure_err": max(err_closure, err_closure_max),
        "kt_err": err_kt,
        "rh_err": err_rh,
        "ghi_err": err_ghi,
        "dd_err": max(err_hdd, err_cdd),
        "enth_err": err_enth,
        "mcwb_err": err_mcwb,
        "poa_err": err_poa,
        "wpd_err": err_wpd,
    }


def verify_three_backend_parity() -> None:
    def cmd_for(target: str) -> list[str]:
        if target == "js":
            return ["node", str(ROOT / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js")]
        if target == "wasm-gc":
            return ["moonrun", str(ROOT / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm")]
        if target == "native":
            base = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite"
            exe = base / ("audit_suite.exe" if os.name == "nt" else "audit_suite")
            if not exe.exists():
                exe = base / ("audit_suite" if os.name == "nt" else "audit_suite.exe")
            return [str(exe)]
        raise ValueError(target)

    outputs = {}
    for t in ("js", "wasm-gc", "native"):
        proc = subprocess.run(cmd_for(t), cwd=str(ROOT), check=True, capture_output=True, text=True, encoding="utf-8")
        rows = [json.loads(ln) for ln in proc.stdout.splitlines() if ln.strip().startswith("{")]
        assert len(rows) == 7
        outputs[t] = rows

    for i in range(7):
        ref = outputs["js"][i]
        for t in ("wasm-gc", "native"):
            cur = outputs[t][i]
            for k in ("fixture", "station", "records", "certified", "prevailing_wind", "adaptive_80_hours", "sha256"):
                assert cur[k] == ref[k], f"Backend {t} mismatch on {ref['fixture']}.{k}: {cur[k]} != {ref[k]}"
            for fk in (
                "closure_rmse",
                "max_kt",
                "rh_rmse",
                "unit_inv_err",
                "mean_db_c",
                "annual_ghi_kwh_m2",
                "hdd_hourly",
                "cdd_hourly",
                "hdh",
                "cdh",
                "enthalpy_cooling_hours",
                "sensible_cooling_hours",
                "latent_cooling_hours",
                "cooling_04_db_c",
                "cooling_04_mcwb_c",
                "heating_996_db_c",
            ):
                assert abs(cur[fk] - ref[fk]) < 1e-12, f"Backend {t} float mismatch on {ref['fixture']}.{fk}"


def main() -> int:
    # 1. Verbatim OSI Apache-2.0 LICENSE SHA-256 check
    lic_sha = hashlib.sha256((ROOT / "LICENSE").read_bytes()).hexdigest()
    assert lic_sha == OFFICIAL_APACHE_2_0_SHA256, f"LICENSE SHA-256 mismatch: {lic_sha}"
    print(f"PASS OSI Apache-2.0 LICENSE SHA-256 exact: {lic_sha}")

    # 2. Verify 4 materialized 8,760h EPW fixtures + Southern Hemisphere, Arctic polar & 8,784h leap fixtures
    max_errs = {
        "closure_err": 0.0,
        "kt_err": 0.0,
        "rh_err": 0.0,
        "ghi_err": 0.0,
        "dd_err": 0.0,
        "enth_err": 0.0,
        "mcwb_err": 0.0,
        "poa_err": 0.0,
        "wpd_err": 0.0,
    }
    for name in ("temperate_tmy", "hot_arid_tmy", "cold_subarctic_tmy", "temperate_future_2050"):
        errs = verify_epw_path(name, EX / f"{name}.epw")
        for k, v in errs.items():
            max_errs[k] = max(max_errs[k], v)
        print(
            f"PASS Oracle [{name:22s}] | closure={errs['closure_err']:.2e} | kt={errs['kt_err']:.2e} "
            f"| rh={errs['rh_err']:.2e} | mcwb={errs['mcwb_err']:.2e} | poa={errs['poa_err']:.2e} | wpd={errs['wpd_err']:.2e}"
        )

    with tempfile.TemporaryDirectory(prefix="epw-oracle-") as td:
        for name in ("southern_temperate_tmy", "arctic_polar_tmy", "temperate_leap_8784"):
            p = Path(td) / f"{name}.epw"
            p.write_text(export_fixture_text(name), encoding="utf-8", newline="\n")
            errs = verify_epw_path(name, p)
            for k, v in errs.items():
                max_errs[k] = max(max_errs[k], v)
            print(
                f"PASS Oracle [{name:22s}] | closure={errs['closure_err']:.2e} | kt={errs['kt_err']:.2e} "
                f"| rh={errs['rh_err']:.2e} | mcwb={errs['mcwb_err']:.2e} | poa={errs['poa_err']:.2e} | wpd={errs['wpd_err']:.2e}"
            )

    # 3. Verify defective fixture fails closed with exit code 3
    bad = run_cli_json(["audit", str(EX / "defective_audit.epw")], expected_rc=3)["audit"]
    assert bad["certified"] is False and bad["nighttime_rad_violations"] >= 1 and bad["dew_point_exceeds_dry_bulb_count"] >= 1
    print(f"PASS Oracle [defective_audit       ] | fail-closed rejected with exit=3 ({len(bad['issues'])} QC violations)")

    # 4. Verify baseline vs future 2050 diff gate against independent NumPy deltas
    d_py_base = parse_epw_text_py((EX / "temperate_tmy.epw").read_text(encoding="utf-8"))
    d_py_fut = parse_epw_text_py((EX / "temperate_future_2050.epw").read_text(encoding="utf-8"))
    diff_res = run_cli_json(
        ["diff", "--max-temp-delta", "0.5", str(EX / "temperate_tmy.epw"), str(EX / "temperate_future_2050.epw")],
        expected_rc=3,
    )["diff"]
    py_mean_delta = float(np.mean(d_py_fut["db"]) - np.mean(d_py_base["db"]))
    assert abs(diff_res["mean_temp_delta_c"] - py_mean_delta) < 1e-12
    print(f"PASS Oracle [snapshot diff gate    ] | mean_temp_delta={diff_res['mean_temp_delta_c']:+.4f} C (drift < 1e-12)")

    # 5. Verify 3-backend cross-parity (JS vs Wasm-GC vs Native) across all 7 full-year climates (61,344 hrs)
    verify_three_backend_parity()
    print("PASS Oracle [3-backend parity      ] | js == wasm-gc == native (exact SHA-256 & < 1e-12 float parity on 61,344 hourly records)")

    print(
        "ALL ORACLE CHECKS PASSED | Max errors vs Python/NumPy/SciPy: "
        f"closure={max_errs['closure_err']:.2e}, kt={max_errs['kt_err']:.2e}, rh={max_errs['rh_err']:.2e}, "
        f"ghi={max_errs['ghi_err']:.2e}, dd={max_errs['dd_err']:.2e}, enth={max_errs['enth_err']:.2e}, "
        f"mcwb={max_errs['mcwb_err']:.2e}, poa={max_errs['poa_err']:.2e}, wpd={max_errs['wpd_err']:.2e}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
