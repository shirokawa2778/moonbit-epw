#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="epw-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        env = os.environ.copy()
        run_cmd(["moon", "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd(
                ["moon", "-C", str(receiver), "check", "--target", target, "--deny-warn"],
                ws,
                env,
            )
            out = run_cmd(
                ["moon", "-C", str(receiver), "run", ".", "--target", target],
                ws,
                env,
            )
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True
            assert payload["record_count"] == 8760
            assert payload["roundtrip_ok"] is True
            assert payload["utf16_ok"] is True
            assert payload["certified"] is True
            assert payload["defect_rejected"] is True
            assert payload["closure_rmse"] < 0.05
            assert 0.4 < payload["max_kt"] < 1.1
            assert payload["unit_drift"] < 1e-12
            assert payload["enthalpy_cooling_hours"] > 0.0
            assert payload["annual_poa_40s_kwh_m2"] > payload["annual_ghi_kwh_m2"]
            assert payload["poa_gain_pct"] > 5.0
            assert 0.9 < payload["mean_air_density_kg_m3"] < 1.15
            assert payload["mean_wind_power_w_m2"] > 10.0
            assert payload["csv_len"] > 900_000
            assert len(payload["csv_sha256"]) == 64
            assert payload["future_diff_exceeded"] is True
            assert len(payload["sha256"]) == 64
            assert payload["climate_svg_len"] > 3000
            assert payload["wind_svg_len"] > 3000
            assert payload["html_len"] > 10000
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | ghi={payload['annual_ghi_kwh_m2']:.2f}kWh/m2 "
                f"| poa40S={payload['annual_poa_40s_kwh_m2']:.2f}kWh/m2 (+{payload['poa_gain_pct']:.1f}%) "
                f"| wpd={payload['mean_wind_power_w_m2']:.1f}W/m2 | sha256={payload['sha256'][:16]} "
                f"| html={payload['html_len']}B"
            )

        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in (
                "record_count",
                "roundtrip_ok",
                "utf16_ok",
                "certified",
                "defect_rejected",
                "prevailing_wind",
                "adaptive_80_hours",
                "future_diff_exceeded",
                "sha256",
                "csv_len",
                "csv_sha256",
            ):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            for fk in (
                "closure_rmse",
                "max_kt",
                "unit_drift",
                "annual_ghi_kwh_m2",
                "annual_poa_40s_kwh_m2",
                "poa_gain_pct",
                "mean_air_density_kg_m3",
                "mean_wind_power_w_m2",
                "hdd_hourly",
                "cdd_hourly",
                "annual_hdh",
                "enthalpy_cooling_hours",
                "cooling_04_db_c",
                "cooling_04_mcwb_c",
                "heating_996_db_c",
            ):
                assert abs(cur[fk] - base[fk]) < 1e-12, (
                    f"Float mismatch on {fk}: js={base[fk]} vs {t}={cur[fk]}"
                )

    print("PASS Standalone public-package consumer verified identical on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
