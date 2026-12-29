#!/usr/bin/env python3
"""Production CLI contract & boundary test suite for tools/epw.cjs (41 real subprocess checks)."""

from __future__ import annotations

import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "epw.cjs"
EX = ROOT / "examples"


def run_cli(args, cwd: Path = ROOT, stdin_bytes: bytes | None = None):
    proc = subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(cwd),
        input=stdin_bytes,
        capture_output=True,
    )
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def main() -> int:
    checks = 0

    # 1. --help exits 0 with schema and subcommands
    rc, out, _ = run_cli(["--help"])
    assert rc == 0 and "moonbit.epw.v1" in out and "--exclusive" in out and "render-html" in out
    checks += 1

    with tempfile.TemporaryDirectory(prefix="epw-cli-") as td:
        tdp = Path(td)

        # 2. inspect full 8760h temperate TMY EPW
        rc, out, _ = run_cli(["inspect", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        insp = json.loads(out)
        assert insp["ok"] is True and insp["schema"] == "moonbit.epw.v1"
        assert insp["record_count"] == 8760 and insp["location"]["city"] == "Boulder-Ref"
        assert len(insp["canonical_sha256_hex"]) == 64
        checks += 1

        # 3. inspect with --out --exclusive writes identical JSON
        insp_json = tdp / "inspect.json"
        rc, out, _ = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "hot_arid_tmy.epw")])
        assert rc == 0 and json.loads(insp_json.read_text(encoding="utf-8")) == json.loads(out)
        checks += 1

        # 4. --exclusive refuses overwrite on second run (exit 2)
        rc, _, err = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "hot_arid_tmy.epw")])
        assert rc == 2 and "exclusive publish" in err
        checks += 1

        # 5. summary on hot-arid desert TMY
        rc, out, _ = run_cli(["summary", str(EX / "hot_arid_tmy.epw")])
        assert rc == 0
        summ = json.loads(out)["summary"]
        assert summ["record_count"] == 8760 and summ["annual_ghi_kwh_m2"] > 2000.0
        assert len(summ["monthly"]) == 12
        checks += 1

        # 6. hdd-cdd in Celsius vs Fahrenheit physical unit invariance < 1e-12 + HDH/CDH + enthalpy_loads
        rc_c, out_c, _ = run_cli(["hdd-cdd", "--hdd-base", "18.0", "--cdd-base", "18.0", "--unit", "c", str(EX / "temperate_tmy.epw")])
        rc_f, out_f, _ = run_cli(["hdd-cdd", "--hdd-base", "18.0", "--cdd-base", "18.0", "--unit", "f", str(EX / "temperate_tmy.epw")])
        assert rc_c == 0 and rc_f == 0
        resp_c = json.loads(out_c)
        dd_c = resp_c["degree_days"]
        dd_f = json.loads(out_f)["degree_days"]
        enth_c = resp_c["enthalpy_loads"]
        assert abs(dd_f["annual_hdd_hourly"] / 1.8 - dd_c["annual_hdd_hourly"]) / dd_c["annual_hdd_hourly"] < 1e-12
        assert abs(dd_f["annual_cdd_hourly"] / 1.8 - dd_c["annual_cdd_hourly"]) / dd_c["annual_cdd_hourly"] < 1e-12
        assert abs(dd_c["annual_hdh"] - 24.0 * dd_c["annual_hdd_hourly"]) < 1e-10
        assert abs(dd_c["annual_cdh"] - 24.0 * dd_c["annual_cdd_hourly"]) < 1e-10
        assert abs(enth_c["valid_hours"] - 8760.0) < 1e-12
        assert abs(enth_c["sensible_cooling_hours"] - (enth_c["sensible_only_hours"] + enth_c["simultaneous_sensible_latent_hours"])) < 1e-12
        checks += 1

        # 7. hdd-cdd invalid unit fails closed with exit 2
        rc, out, _ = run_cli(["hdd-cdd", "--unit", "kelvin", str(EX / "temperate_tmy.epw")])
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 8. design-days on cold subarctic TMY
        rc, out, _ = run_cli(["design-days", str(EX / "cold_subarctic_tmy.epw")])
        assert rc == 0
        dday = json.loads(out)["design_days"]
        assert dday["valid_hours"] == 8760 and dday["heating_996_db_c"] < -20.0
        assert dday["cooling_04_mcwb_c"] < dday["cooling_04_db_c"]
        checks += 1

        # 9. wind-rose on temperate TMY verifies 16 sectors and exact conservation
        rc, out, _ = run_cli(["wind-rose", "--calm-threshold", "0.5", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        wr = json.loads(out)["wind_rose"]
        assert len(wr["sectors"]) == 16 and wr["valid_hours"] == 8760
        assert wr["calm_count"] + sum(s["count"] for s in wr["sectors"]) == 8760
        checks += 1

        # 10. comfort (ASHRAE 55 adaptive + 6-zone bioclimatic partition)
        rc, out, _ = run_cli(["comfort", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        cmf = json.loads(out)["comfort"]
        zone_sum = (
            cmf["comfort_static_hours"]
            + cmf["natural_ventilation_hours"]
            + cmf["dehumidification_hours"]
            + cmf["active_cooling_hours"]
            + cmf["passive_solar_heating_hours"]
            + cmf["active_heating_hours"]
        )
        assert zone_sum == cmf["valid_hours"] == 8760
        assert cmf["adaptive_90_hours"] <= cmf["adaptive_80_hours"]
        checks += 1

        # 11. audit certified temperate TMY -> exit 0
        rc, out, _ = run_cli(["audit", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        aud = json.loads(out)["audit"]
        assert aud["certified"] is True and aud["solar_closure_rmse_wh_m2"] < 0.05
        checks += 1

        # 12. audit certified hot-arid & cold-subarctic -> exit 0
        rc_h, out_h, _ = run_cli(["audit", str(EX / "hot_arid_tmy.epw")])
        rc_c, out_c, _ = run_cli(["audit", str(EX / "cold_subarctic_tmy.epw")])
        assert rc_h == 0 and rc_c == 0
        assert json.loads(out_h)["audit"]["certified"] is True
        assert json.loads(out_c)["audit"]["certified"] is True
        checks += 1

        # 13. audit defective_audit.epw -> exit 3 (fail-closed gate!)
        rc, out, _ = run_cli(["audit", str(EX / "defective_audit.epw")])
        assert rc == 3
        bad_aud = json.loads(out)["audit"]
        assert bad_aud["certified"] is False and len(bad_aud["issues"]) >= 5
        checks += 1

        # 14. audit strict closure threshold rejection -> exit 3
        rc, out, _ = run_cli(["audit", "--max-closure-rmse", "0.001", str(EX / "temperate_tmy.epw")])
        assert rc == 3 and json.loads(out)["audit"]["certified"] is False
        checks += 1

        # 15. roundtrip writes canonical EPW with --out --exclusive
        rt_epw = tdp / "roundtrip.epw"
        rc, out, _ = run_cli(["roundtrip", "--out", str(rt_epw), "--exclusive", str(EX / "temperate_tmy.epw")])
        assert rc == 0 and rt_epw.is_file()
        rt_meta = json.loads(out)
        assert rt_meta["ok"] is True and rt_meta["exact_roundtrip_eq"] is True and rt_meta["record_count"] == 8760
        checks += 1

        # 16. diff original vs roundtrip passes within 1e-12 (exit 0)
        rc, out, _ = run_cli([
            "diff",
            "--max-temp-delta", "1e-12",
            "--max-dd-delta", "1e-12",
            "--max-ghi-rel", "1e-12",
            "--max-design-delta", "1e-12",
            str(EX / "temperate_tmy.epw"),
            str(rt_epw),
        ])
        assert rc == 0
        d0 = json.loads(out)["diff"]
        assert d0["within_tolerance"] is True and d0["max_abs_temp_diff_c"] == 0.0
        checks += 1

        # 17. diff baseline vs 2050 warming scenario fails tight gate with exit 3
        rc, out, _ = run_cli([
            "diff",
            "--max-temp-delta", "0.5",
            str(EX / "temperate_tmy.epw"),
            str(EX / "temperate_future_2050.epw"),
        ])
        assert rc == 3
        dfut = json.loads(out)["diff"]
        assert dfut["within_tolerance"] is False and abs(dfut["mean_temp_delta_c"] - 2.5) < 0.05
        checks += 1

        # 18. diff baseline vs 2050 passes relaxed gate with exit 0
        rc, out, _ = run_cli([
            "diff",
            "--max-temp-delta", "3.0",
            "--max-dd-delta", "700",
            "--max-ghi-rel", "0.05",
            "--max-design-delta", "4.0",
            str(EX / "temperate_tmy.epw"),
            str(EX / "temperate_future_2050.epw"),
        ])
        assert rc == 0 and json.loads(out)["diff"]["within_tolerance"] is True
        checks += 1

        # 19. render-svg --mode climate with --out --exclusive
        clim_svg = tdp / "climate.svg"
        rc, out, _ = run_cli(["render-svg", "--mode", "climate", "--out", str(clim_svg), "--exclusive", str(EX / "temperate_tmy.epw")])
        assert rc == 0 and clim_svg.is_file()
        svg_txt = clim_svg.read_text(encoding="utf-8")
        assert svg_txt.startswith("<svg ") and "AUDIT CERTIFIED" in svg_txt and svg_txt.endswith("</svg>\n")
        checks += 1

        # 20. render-svg --mode wind-rose to stdout
        rc, out, _ = run_cli(["render-svg", "--mode", "wind-rose", str(EX / "hot_arid_tmy.epw")])
        assert rc == 0 and out.startswith("<svg ") and "16-Sector Polar Wind Rose" in out and out.endswith("</svg>\n")
        checks += 1

        # 21. render-html offline report with --out --exclusive
        rep_html = tdp / "climate report 气候.html"
        rc, out, _ = run_cli(["render-html", "--out", str(rep_html), "--exclusive", str(EX / "temperate_tmy.epw")])
        assert rc == 0 and rep_html.is_file()
        html_txt = rep_html.read_text(encoding="utf-8")
        assert html_txt.startswith("<!DOCTYPE html>") and "ASHRAE Climatic Design Conditions" in html_txt and html_txt.endswith("</html>\n")
        checks += 1

        # 22. --stdin with UTF-8 BOM + CRLF succeeds cleanly
        bom_crlf = b"\xef\xbb\xbf" + (EX / "temperate_tmy.epw").read_bytes().replace(b"\n", b"\r\n")
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=bom_crlf)
        assert rc == 0 and json.loads(out)["record_count"] == 8760
        checks += 1

        # 23. '-' alias for stdin works for audit with --allow-partial on partial 1-day slice
        lines = (EX / "temperate_tmy.epw").read_text(encoding="utf-8").splitlines()
        one_day = ("\n".join(lines[:32]) + "\n").encode("utf-8")
        rc_strict, out_strict, _ = run_cli(["audit", "-"], stdin_bytes=one_day)
        rc_part, out_part, _ = run_cli(["audit", "--allow-partial", "-"], stdin_bytes=one_day)
        assert rc_strict == 3 and json.loads(out_strict)["audit"]["certified"] is False
        assert rc_part == 0 and json.loads(out_part)["audit"]["certified"] is True
        checks += 1

        # 24. cross-CWD invocation from temp directory works seamlessly
        rc, out, _ = run_cli(["inspect", str(EX / "cold_subarctic_tmy.epw")], cwd=tdp)
        assert rc == 0 and json.loads(out)["location"]["city"] == "Fairbanks-Ref"
        checks += 1

        # 25. valid UTF-16 LE BOM & UTF-16 BE BOM + CRLF inputs produce identical SHA-256 to UTF-8!
        raw_txt = (EX / "temperate_tmy.epw").read_text(encoding="utf-8")
        crlf_txt = raw_txt.replace("\n", "\r\n")
        u16le_bytes = b"\xff\xfe" + crlf_txt.encode("utf-16-le")
        u16be_bytes = b"\xfe\xff" + crlf_txt.encode("utf-16-be")
        rc_le, out_le, _ = run_cli(["inspect", "--stdin"], stdin_bytes=u16le_bytes)
        rc_be, out_be, _ = run_cli(["inspect", "--stdin"], stdin_bytes=u16be_bytes)
        assert rc_le == 0 and rc_be == 0
        assert json.loads(out_le)["canonical_sha256_hex"] == insp["canonical_sha256_hex"]
        assert json.loads(out_be)["canonical_sha256_hex"] == insp["canonical_sha256_hex"]
        checks += 1

        # 26. malformed odd-length UTF-16 LE BOM rejected fail-closed with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"\xff\xfe\x4c")
        assert rc == 2 and "UTF-16" in err
        checks += 1

        # 27. invalid mid-stream UTF-8 sequence rejected fail-closed with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"LOCATION,\xc3\x28\n")
        assert rc == 2 and "Invalid UTF-8" in err
        checks += 1

        # 28. audit --max-kt rejects super-extraterrestrial clearness index spike (exit 3)
        rc_kt, out_kt, _ = run_cli(["audit", "--max-kt", "0.5", str(EX / "temperate_tmy.epw")])
        assert rc_kt == 3
        kt_aud = json.loads(out_kt)["audit"]
        assert kt_aud["certified"] is False and kt_aud["clearness_index_violations"] > 0
        checks += 1

        # 29. malformed EPW (bad latitude > 90) rejected with exit 2 and JSON diagnostic
        bad_loc_parts = lines[0].split(",")
        bad_loc_parts[6] = "95.0"
        bad_lat = ("\n".join([",".join(bad_loc_parts)] + lines[1:32]) + "\n").encode("utf-8")
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=bad_lat)
        assert rc == 2 and json.loads(out)["ok"] is False and "InvalidCoordinate" in out
        checks += 1

        # 30. truncated data row (< 35 cols) rejected with exit 2 and line number
        trunc = ("\n".join(lines[:8] + ["2023,1,1,1,60,?9,10.0,5.0"]) + "\n").encode("utf-8")
        rc, out, _ = run_cli(["summary", "--stdin"], stdin_bytes=trunc)
        assert rc == 2 and json.loads(out)["ok"] is False and "InvalidFieldCount" in out
        checks += 1

        # 31. empty stdin rejected with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"")
        assert rc == 2 and "Empty input" in err
        checks += 1

        # 32. embedded NUL byte rejected fail-closed with exit 2
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"LOCATION\x00,City\n")
        assert rc == 2 and "NUL" in err
        checks += 1

        # 33. unknown option, bad --mode, and --exclusive without --out rejected with exit 2
        rc_a, _, _ = run_cli(["inspect", "--unknown-flag", str(EX / "temperate_tmy.epw")])
        rc_b, _, _ = run_cli(["inspect", "--exclusive", str(EX / "temperate_tmy.epw")])
        rc_c, _, _ = run_cli(["render-svg", "--mode", "badmode", str(EX / "temperate_tmy.epw")])
        assert rc_a == 2 and rc_b == 2 and rc_c == 2
        checks += 1

        # 34. poa subcommand (Hay-Davies 40 deg South in Boulder outperforms horizontal GHI)
        rc, out, _ = run_cli(["poa", "--tilt", "40", "--azimuth", "180", "--model", "hay-davies", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        poa_hd = json.loads(out)["poa"]
        assert poa_hd["annual_poa_total_kwh_m2"] > poa_hd["annual_ghi_kwh_m2"]
        assert poa_hd["transposition_gain_pct"] > 5.0 and len(poa_hd["monthly"]) == 12
        checks += 1

        # 35. poa horizontal invariance (tilt=0 isotropic matches annual GHI closely)
        rc, out, _ = run_cli(["poa", "--tilt", "0", "--azimuth", "180", "--model", "isotropic", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        poa_0 = json.loads(out)["poa"]
        assert abs(poa_0["annual_poa_total_kwh_m2"] - poa_0["annual_ghi_kwh_m2"]) < 1.0
        assert poa_0["annual_poa_ground_kwh_m2"] == 0.0
        checks += 1

        # 36. poa invalid model & out-of-range tilt rejected fail-closed with exit 2
        rc_m, out_m, _ = run_cli(["poa", "--model", "perez99", str(EX / "temperate_tmy.epw")])
        rc_t, out_t, _ = run_cli(["poa", "--tilt", "200", str(EX / "temperate_tmy.epw")])
        assert rc_m == 2 and json.loads(out_m)["ok"] is False
        assert rc_t == 2 and json.loads(out_t)["ok"] is False
        checks += 1

        # 37. wind-power subcommand returns density-corrected W/m^2, kWh/m^2, and NREL class
        rc, out, _ = run_cli(["wind-power", str(EX / "cold_subarctic_tmy.epw")])
        assert rc == 0
        wp = json.loads(out)["wind_power"]
        assert wp["valid_hours"] == 8760 and wp["mean_air_density_kg_m3"] > 1.25
        assert wp["mean_wind_power_density_w_m2"] > 0.0 and 1 <= wp["nrel_wind_class"] <= 7
        checks += 1

        # 38. csv subcommand writes 21-column POA hourly CSV via --out --exclusive
        csv_path = tdp / "boulder_poa.csv"
        rc, out, _ = run_cli(["csv", "--tilt", "40", "--azimuth", "180", "--out", str(csv_path), "--exclusive", str(EX / "temperate_tmy.epw")])
        assert rc == 0 and csv_path.is_file()
        csv_meta = json.loads(out)
        assert csv_meta["ok"] is True and csv_meta["include_poa"] is True
        csv_lines = csv_path.read_text(encoding="utf-8").splitlines()
        assert len(csv_lines) == 8761 and csv_lines[0].endswith(",poa_ground_wh_m2")
        checks += 1

        # 39. csv subcommand without --tilt writes 17-column standard hourly CSV to stdout
        rc, out, _ = run_cli(["csv", str(EX / "temperate_tmy.epw")])
        assert rc == 0
        std_lines = out.splitlines()
        assert len(std_lines) == 8761 and std_lines[0].endswith(",wind_power_w_m2")
        checks += 1

        # 40. legacy 33-col DOE IWEC/TMY2 & blank col 34-35 rows accepted via CLI stdin
        legacy_row_33 = ",".join(lines[8].split(",")[:33])
        legacy_row_blank = ",".join(lines[9].split(",")[:33]) + ",,"
        legacy_epw = ("\n".join(lines[:8] + [legacy_row_33, legacy_row_blank]) + "\n").encode("utf-8")
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=legacy_epw)
        assert rc == 0 and json.loads(out)["record_count"] == 2
        checks += 1

        # 41. >16 MiB oversized input rejected fail-closed with exit 2 (DoS protection)
        big_file = tdp / "oversized.epw"
        big_file.write_bytes(b"A" * (16 * 1024 * 1024 + 64))
        rc, _, err = run_cli(["inspect", str(big_file)])
        assert rc == 2 and "16 MiB" in err
        checks += 1

    print(f"PASS CLI contract suite verified {checks} real subprocess checks on tools/epw.cjs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
