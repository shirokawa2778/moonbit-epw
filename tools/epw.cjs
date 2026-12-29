#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const MAX_INPUT_BYTES = 16 * 1024 * 1024; // 16 MiB DoS protection cap

const HELP_TEXT = `moonbit-epw CLI (Pure MoonBit U.S. DOE EnergyPlus Weather .epw Engine)

Usage:
  node tools/epw.cjs --help
  node tools/epw.cjs inspect [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs summary [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs poa [--tilt <deg>] [--azimuth <deg>] [--albedo <0..1>] [--model <hay-davies|isotropic>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs hdd-cdd [--hdd-base <C>] [--cdd-base <C>] [--unit <c|f>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs design-days [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs wind-rose [--calm-threshold <m/s>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs wind-power [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs comfort [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs audit [--max-missing-pct <pct>] [--max-closure-rmse <Wh/m2>] [--max-closure-max <Wh/m2>] [--max-night-rad <Wh/m2>] [--max-kt <k_t>] [--dp-tol <C>] [--max-rh-err <pct>] [--max-p-dev <rel>] [--allow-partial] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs diff [--hdd-base <C>] [--cdd-base <C>] [--max-temp-delta <C>] [--max-dd-delta <dd>] [--max-ghi-rel <rel>] [--max-design-delta <C>] [--out <file> [--exclusive]] <fileA> <fileB>
  node tools/epw.cjs roundtrip [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs csv [--tilt <deg>] [--azimuth <deg>] [--albedo <0..1>] [--model <hay-davies|isotropic>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs render-svg [--mode <climate|wind-rose>] [--title <text>] [--calm-threshold <m/s>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/epw.cjs render-html [--title <text>] [--out <file> [--exclusive]] <input | --stdin | ->

Options:
  --stdin              Read .epw text strictly (UTF-8/UTF-16 BOM, <= 16 MiB) from stdin (equivalent to '-')
  --out <file>         Write primary output to <file> (JSON / .epw / CSV / SVG / HTML)
  --exclusive          Publish --out atomically via temp file + fsync + hard-link; fail if target exists

JSON Schema:
  All JSON responses include "schema": "moonbit.epw.v1".

Exit codes:
  0  Success / valid / audit certified / diff within tolerance
  2  Usage, file I/O, >16 MiB oversized input, invalid UTF-8/UTF-16, exclusive collision, or malformed .epw
  3  Audit certification failed OR diff exceeded tolerance gate
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

function decodeStrictText(buf, label) {
  if (buf.length === 0) {
    console.error(`Empty input from ${label}`);
    process.exit(2);
  }
  if (buf.length > MAX_INPUT_BYTES) {
    console.error(
      `Input ${label} exceeds maximum permitted size of ${MAX_INPUT_BYTES} bytes (16 MiB): got ${buf.length} bytes`
    );
    process.exit(2);
  }
  // Support UTF-16 LE BOM and UTF-16 BE BOM strictly (fail-closed on odd bytes, unpaired surrogates, NUL)
  if (buf.length >= 2 && buf[0] === 0xff && buf[1] === 0xfe) {
    if ((buf.length - 2) % 2 !== 0) {
      console.error(`Invalid UTF-16 LE byte length (${buf.length}) in ${label}`);
      process.exit(2);
    }
    const body = buf.subarray(2);
    for (let i = 0; i < body.length; i += 2) {
      const cu = body[i] | (body[i + 1] << 8);
      if (cu === 0) {
        console.error(`Embedded NUL code unit in UTF-16 LE ${label}`);
        process.exit(2);
      }
    }
    const decoder = new TextDecoder("utf-16le", { fatal: true });
    try {
      return decoder.decode(body);
    } catch (err) {
      console.error(`Invalid UTF-16 LE byte sequence in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  if (buf.length >= 2 && buf[0] === 0xfe && buf[1] === 0xff) {
    if ((buf.length - 2) % 2 !== 0) {
      console.error(`Invalid UTF-16 BE byte length (${buf.length}) in ${label}`);
      process.exit(2);
    }
    const swapped = Buffer.allocUnsafe(buf.length - 2);
    for (let i = 2; i < buf.length; i += 2) {
      const cu = (buf[i] << 8) | buf[i + 1];
      if (cu === 0) {
        console.error(`Embedded NUL code unit in UTF-16 BE ${label}`);
        process.exit(2);
      }
      swapped[i - 2] = buf[i + 1];
      swapped[i - 1] = buf[i];
    }
    const decoder = new TextDecoder("utf-16le", { fatal: true });
    try {
      return decoder.decode(swapped);
    } catch (err) {
      console.error(`Invalid UTF-16 BE byte sequence in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  if (buf.includes(0x00)) {
    console.error(`Embedded NUL byte (0x00) in UTF-8 ${label}`);
    process.exit(2);
  }
  const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: false });
  try {
    return decoder.decode(buf);
  } catch (err) {
    console.error(`Invalid UTF-8 byte sequence in ${label}: ${err.message}`);
    process.exit(2);
  }
}

function readTextInput(argPath) {
  let raw;
  const isStdin = argPath === "-" || argPath === "--stdin";
  if (isStdin) {
    try {
      raw = fs.readFileSync(0);
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    return decodeStrictText(raw, "stdin");
  }
  try {
    const st = fs.statSync(argPath);
    if (st.size > MAX_INPUT_BYTES) {
      console.error(
        `Input '${argPath}' exceeds maximum permitted size of ${MAX_INPUT_BYTES} bytes (16 MiB): got ${st.size} bytes`
      );
      process.exit(2);
    }
    raw = fs.readFileSync(argPath);
  } catch (err) {
    console.error(`Failed to read file '${argPath}': ${err.message}`);
    process.exit(2);
  }
  return decodeStrictText(raw, `'${argPath}'`);
}

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  const buf = Buffer.isBuffer(content) ? content : Buffer.from(content, "utf8");
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, buf);
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  const tmpName = `.epw-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, buf);
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseFloatOpt(name, raw) {
  if (raw === "" || !Number.isFinite(Number(raw))) {
    console.error(`${name} must be a finite number, got '${raw}'`);
    process.exit(2);
  }
  return Number(raw);
}

function parseArgs(argv) {
  const opts = {
    stdin: false,
    out: null,
    exclusive: false,
    hddBase: 18.0,
    cddBase: 18.0,
    unit: "c",
    calmThreshold: 0.5,
    maxMissingPct: 5.0,
    maxClosureRmse: 25.0,
    maxClosureMax: 120.0,
    maxNightRad: 15.0,
    maxKt: 1.2,
    dpTol: 0.5,
    maxRhErr: 10.0,
    maxPDev: 0.15,
    allowPartial: false,
    maxTempDelta: 0.5,
    maxDdDelta: 50.0,
    maxGhiRel: 0.02,
    maxDesignDelta: 1.0,
    mode: "climate",
    title: "",
    tilt: null,
    azimuth: 180.0,
    albedo: 0.2,
    poaModel: "hay-davies",
    positional: [],
  };
  let i = 0;
  function needVal(flag) {
    if (i + 1 >= argv.length) {
      console.error(`Missing value for ${flag}`);
      process.exit(2);
    }
    i += 1;
    return argv[i];
  }
  while (i < argv.length) {
    const a = argv[i];
    if (a === "--stdin") {
      opts.stdin = true;
    } else if (a === "--exclusive") {
      opts.exclusive = true;
    } else if (a === "--allow-partial") {
      opts.allowPartial = true;
    } else if (a === "--out") {
      opts.out = needVal(a);
    } else if (a === "--hdd-base") {
      opts.hddBase = parseFloatOpt(a, needVal(a));
    } else if (a === "--cdd-base") {
      opts.cddBase = parseFloatOpt(a, needVal(a));
    } else if (a === "--unit") {
      opts.unit = needVal(a);
    } else if (a === "--calm-threshold") {
      opts.calmThreshold = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-missing-pct") {
      opts.maxMissingPct = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-closure-rmse") {
      opts.maxClosureRmse = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-closure-max") {
      opts.maxClosureMax = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-night-rad") {
      opts.maxNightRad = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-kt") {
      opts.maxKt = parseFloatOpt(a, needVal(a));
    } else if (a === "--dp-tol") {
      opts.dpTol = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-rh-err") {
      opts.maxRhErr = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-p-dev") {
      opts.maxPDev = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-temp-delta") {
      opts.maxTempDelta = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-dd-delta") {
      opts.maxDdDelta = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-ghi-rel") {
      opts.maxGhiRel = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-design-delta") {
      opts.maxDesignDelta = parseFloatOpt(a, needVal(a));
    } else if (a === "--mode") {
      opts.mode = needVal(a);
    } else if (a === "--title") {
      opts.title = needVal(a);
    } else if (a === "--tilt") {
      opts.tilt = parseFloatOpt(a, needVal(a));
    } else if (a === "--azimuth") {
      opts.azimuth = parseFloatOpt(a, needVal(a));
    } else if (a === "--albedo") {
      opts.albedo = parseFloatOpt(a, needVal(a));
    } else if (a === "--model") {
      opts.poaModel = needVal(a);
    } else if (a === "-") {
      opts.positional.push("-");
    } else if (a.startsWith("--")) {
      console.error(`Unknown option '${a}'`);
      process.exit(2);
    } else {
      opts.positional.push(a);
    }
    i += 1;
  }
  if (opts.exclusive && !opts.out) {
    console.error("--exclusive requires --out <file>");
    process.exit(2);
  }
  return opts;
}

function resolveSingleInput(opts) {
  if (opts.stdin && opts.positional.length > 0) {
    console.error("Cannot combine --stdin with a positional input path");
    process.exit(2);
  }
  if (opts.stdin) {
    return readTextInput("--stdin");
  }
  if (opts.positional.length !== 1) {
    console.error("Expected exactly one input file path (or --stdin / '-')");
    process.exit(2);
  }
  return readTextInput(opts.positional[0]);
}

function handleJsonEnvelope(rawJson, opts, customExitCodeFn) {
  let obj;
  try {
    obj = JSON.parse(rawJson);
  } catch (err) {
    console.error(`Internal JSON parse error: ${err.message}`);
    process.exit(2);
  }
  const formatted = JSON.stringify(obj, null, 2) + "\n";
  if (!obj.ok) {
    writeStdoutAndExit(formatted, 2);
    return;
  }
  const code = customExitCodeFn ? customExitCodeFn(obj) : 0;
  if (opts.out) {
    writeFileOutput(opts.out, formatted, opts.exclusive);
  }
  writeStdoutAndExit(formatted, code);
}

function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }

  const cmd = argv[0];
  const opts = parseArgs(argv.slice(1));
  const core = loadCore();

  if (cmd === "inspect") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.inspect_json(text), opts);
  } else if (cmd === "summary") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.summary_json(text), opts);
  } else if (cmd === "poa") {
    const text = resolveSingleInput(opts);
    const tiltVal = opts.tilt === null ? 30.0 : opts.tilt;
    handleJsonEnvelope(
      core.poa_json(text, tiltVal, opts.azimuth, opts.albedo, opts.poaModel),
      opts
    );
  } else if (cmd === "hdd-cdd") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(
      core.hdd_cdd_json(text, opts.hddBase, opts.cddBase, opts.unit),
      opts
    );
  } else if (cmd === "design-days") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.design_days_json(text), opts);
  } else if (cmd === "wind-rose") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.wind_rose_json(text, opts.calmThreshold), opts);
  } else if (cmd === "wind-power") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.wind_power_json(text), opts);
  } else if (cmd === "comfort") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.comfort_json(text), opts);
  } else if (cmd === "audit") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(
      core.audit_json(
        text,
        opts.maxMissingPct,
        opts.maxClosureRmse,
        opts.maxClosureMax,
        opts.maxNightRad,
        opts.maxKt,
        opts.dpTol,
        opts.maxRhErr,
        opts.maxPDev,
        !opts.allowPartial
      ),
      opts,
      (obj) => (obj.audit && obj.audit.certified ? 0 : 3)
    );
  } else if (cmd === "diff") {
    if (opts.stdin || opts.positional.length !== 2) {
      console.error("diff requires exactly two file paths: <fileA> <fileB>");
      process.exit(2);
    }
    const textA = readTextInput(opts.positional[0]);
    const textB = readTextInput(opts.positional[1]);
    handleJsonEnvelope(
      core.diff_json(
        textA,
        textB,
        opts.hddBase,
        opts.cddBase,
        opts.maxTempDelta,
        opts.maxDdDelta,
        opts.maxGhiRel,
        opts.maxDesignDelta
      ),
      opts,
      (obj) => (obj.diff && obj.diff.within_tolerance ? 0 : 3)
    );
  } else if (cmd === "roundtrip") {
    const text = resolveSingleInput(opts);
    const obj = JSON.parse(core.roundtrip_json(text));
    if (!obj.ok) {
      writeStdoutAndExit(JSON.stringify(obj, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, obj.content, opts.exclusive);
      const summary = {
        ok: true,
        schema: obj.schema,
        record_count: obj.record_count,
        exact_roundtrip_eq: obj.exact_roundtrip_eq,
        sha256_hex: obj.sha256_hex,
        output_path: opts.out,
        output_bytes: Buffer.byteLength(obj.content, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(obj.content, 0);
    }
  } else if (cmd === "csv") {
    const text = resolveSingleInput(opts);
    const tiltVal = opts.tilt === null ? -1.0 : opts.tilt;
    const csvOut = core.export_csv_text(
      text,
      tiltVal,
      opts.azimuth,
      opts.albedo,
      opts.poaModel
    );
    if (csvOut.startsWith("{")) {
      writeStdoutAndExit(csvOut + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, csvOut, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.epw.v1",
        output_path: opts.out,
        output_bytes: Buffer.byteLength(csvOut, "utf8"),
        include_poa: opts.tilt !== null,
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(csvOut, 0);
    }
  } else if (cmd === "render-svg") {
    const text = resolveSingleInput(opts);
    let rendered;
    if (opts.mode === "climate") {
      rendered = core.render_svg_climate(text, opts.title);
    } else if (opts.mode === "wind-rose") {
      rendered = core.render_svg_wind_rose(text, opts.title, opts.calmThreshold);
    } else {
      console.error(`Invalid --mode '${opts.mode}' (expected climate or wind-rose)`);
      process.exit(2);
    }
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.epw.v1",
        mode: opts.mode,
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else if (cmd === "render-html") {
    const text = resolveSingleInput(opts);
    const rendered = core.render_html_report(text, opts.title);
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.epw.v1",
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else {
    console.error(`Unknown subcommand '${cmd}'. Run --help for usage.`);
    process.exit(2);
  }
}

main();
