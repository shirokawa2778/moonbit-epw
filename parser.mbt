///|
fn is_ascii_ws(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 11 || c == 12 || c == 13
}

///|
fn is_finite_double(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Return true when `year` is a Gregorian leap year.
pub fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
/// Return the number of calendar days in `(year, month)` (`1..12`), or `0` if invalid.
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Return the number of calendar days in `month` (`1..12`) for a leap or non-leap year.
pub fn days_in_month_flag(month : Int32, is_leap : Bool) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Compute 1-based day-of-year (`1..365` or `1..366`) for `(month, day)`.
pub fn day_of_year(month : Int32, day : Int32, is_leap : Bool) -> Int32 {
  let offsets_std : FixedArray[Int32] = [
    0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334,
  ]
  let offsets_leap : FixedArray[Int32] = [
    0, 31, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335,
  ]
  if month < 1 || month > 12 {
    return 1
  }
  let base = if is_leap {
    offsets_leap[month - 1]
  } else {
    offsets_std[month - 1]
  }
  base + day
}

///|
fn slice_to_string(s : String, start : Int32, end : Int32) -> String {
  if end <= start {
    return ""
  }
  let sb = StringBuilder(capacity=end - start)
  for i in start..<end {
    sb.write_char(s[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn trim_bounds(s : String, start : Int32, end : Int32) -> (Int32, Int32) {
  let mut a = start
  let mut b = end
  while a < b && is_ascii_ws(s[a].to_int()) {
    a = a + 1
  }
  while b > a && is_ascii_ws(s[b - 1].to_int()) {
    b = b - 1
  }
  (a, b)
}

///|
fn trim_ascii(s : String) -> String {
  let (a, b) = trim_bounds(s, 0, s.length())
  slice_to_string(s, a, b)
}

///|
fn ascii_to_upper(s : String) -> String {
  let n = s.length()
  let sb = StringBuilder(capacity=n)
  for i in 0..<n {
    let c = s[i].to_int()
    if c >= 97 && c <= 122 {
      sb.write_char((c - 32).unsafe_to_char())
    } else {
      sb.write_char(c.unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
fn is_blank_range(s : String, start : Int32, end : Int32) -> Bool {
  for i in start..<end {
    let c = s[i].to_int()
    if !is_ascii_ws(c) && c != 10 {
      return false
    }
  }
  true
}

///|
/// Split CSV header line into trimmed field strings (preserving empty fields between commas).
fn split_csv_fields(s : String, start : Int32, end : Int32) -> Array[String] {
  let out : Array[String] = []
  let mut fstart = start
  for i in start..<end {
    if s[i].to_int() == 44 {
      let (a, b) = trim_bounds(s, fstart, i)
      out.push(slice_to_string(s, a, b))
      fstart = i + 1
    }
  }
  let (a, b) = trim_bounds(s, fstart, end)
  out.push(slice_to_string(s, a, b))
  out
}

///|
/// Extract 1-based line ranges `(line_no, start, end)` handling UTF-8 BOM, CRLF, LF, and CR.
fn scan_line_ranges(raw : String) -> Array[(Int32, Int32, Int32)] {
  let n = raw.length()
  let mut i = if n > 0 && raw[0].to_int() == 0xFEFF { 1 } else { 0 }
  let lines : Array[(Int32, Int32, Int32)] = []
  let mut line_start = i
  let mut line_no = 1
  while i < n {
    let c = raw[i].to_int()
    if c == 13 {
      lines.push((line_no, line_start, i))
      if i + 1 < n && raw[i + 1].to_int() == 10 {
        i = i + 2
      } else {
        i = i + 1
      }
      line_start = i
      line_no = line_no + 1
    } else if c == 10 {
      lines.push((line_no, line_start, i))
      i = i + 1
      line_start = i
      line_no = line_no + 1
    } else {
      i = i + 1
    }
  }
  if line_start < n {
    lines.push((line_no, line_start, n))
  }
  lines
}

///|
/// Strictly parse an ASCII signed integer directly from `s[start:end]`.
fn parse_int_slice(
  s : String,
  start : Int32,
  end : Int32,
  line : Int32,
  field : String,
) -> Result[Int32, EpwError] {
  let (a, b) = trim_bounds(s, start, end)
  if a >= b {
    return Err(InvalidNumber(line, field, ""))
  }
  let mut i = a
  let first = s[i].to_int()
  if first == 43 || first == 45 {
    i = i + 1
  }
  if i >= b {
    return Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
  }
  while i < b {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
    }
    i = i + 1
  }
  try @string.parse_int(s[a:b]) catch {
    _ => Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
  } noraise {
    v => Ok(v)
  }
}

///|
/// Strictly parse a finite ASCII floating-point number (including `.999` and scientific notation).
fn parse_double_slice(
  s : String,
  start : Int32,
  end : Int32,
  line : Int32,
  field : String,
) -> Result[Double, EpwError] {
  let (a, b) = trim_bounds(s, start, end)
  if a >= b {
    return Err(InvalidNumber(line, field, ""))
  }
  let mut i = a
  let first = s[i].to_int()
  if first == 43 || first == 45 {
    i = i + 1
  }
  let mut has_digits = false
  while i < b && s[i].to_int() >= 48 && s[i].to_int() <= 57 {
    has_digits = true
    i = i + 1
  }
  if i < b && s[i].to_int() == 46 {
    i = i + 1
    while i < b && s[i].to_int() >= 48 && s[i].to_int() <= 57 {
      has_digits = true
      i = i + 1
    }
  }
  if !has_digits {
    return Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
  }
  if i < b && (s[i].to_int() == 101 || s[i].to_int() == 69) {
    i = i + 1
    if i < b && (s[i].to_int() == 43 || s[i].to_int() == 45) {
      i = i + 1
    }
    let mut exp_digits = false
    while i < b && s[i].to_int() >= 48 && s[i].to_int() <= 57 {
      exp_digits = true
      i = i + 1
    }
    if !exp_digits {
      return Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
    }
  }
  if i != b {
    return Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
  }
  // Normalize leading '.' (e.g., `.999` -> `0.999`, `-.5` -> `-0.5`) for parser compatibility
  let parsed_res : Result[Double, EpwError] = if s[a].to_int() == 46 {
    let norm = "0" + slice_to_string(s, a, b)
    try @string.parse_double(norm[:]) catch {
      _ => Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
    } noraise {
      v => Ok(v)
    }
  } else if (s[a].to_int() == 45 || s[a].to_int() == 43) &&
    a + 1 < b &&
    s[a + 1].to_int() == 46 {
    let sign = if s[a].to_int() == 45 { "-0" } else { "+0" }
    let norm = sign + slice_to_string(s, a + 1, b)
    try @string.parse_double(norm[:]) catch {
      _ => Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
    } noraise {
      v => Ok(v)
    }
  } else {
    try @string.parse_double(s[a:b]) catch {
      _ => Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
    } noraise {
      v => Ok(v)
    }
  }
  match parsed_res {
    Err(e) => Err(e)
    Ok(v) =>
      if !is_finite_double(v) {
        Err(InvalidNumber(line, field, slice_to_string(s, a, b)))
      } else {
        Ok(v)
      }
  }
}

///|
fn parse_int_token(
  tok : String,
  line : Int32,
  field : String,
) -> Result[Int32, EpwError] {
  parse_int_slice(tok, 0, tok.length(), line, field)
}

///|
fn parse_double_token(
  tok : String,
  line : Int32,
  field : String,
) -> Result[Double, EpwError] {
  parse_double_slice(tok, 0, tok.length(), line, field)
}

///|
fn parse_optional_double_token(
  tok : String,
  line : Int32,
  field : String,
) -> Result[Double?, EpwError] {
  let t = trim_ascii(tok)
  if t.length() == 0 {
    return Ok(None)
  }
  match parse_double_token(t, line, field) {
    Ok(v) => Ok(Some(v))
    Err(e) => Err(e)
  }
}

///|
fn parse_location_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwLocation, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 10 {
    return Err(InvalidFieldCount(line_no, 10, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "LOCATION" {
    return Err(
      MalformedHeader(line_no, "LOCATION", "Found tag '" + fields[0] + "'"),
    )
  }
  let lat = match parse_double_token(fields[6], line_no, "latitude_deg") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if lat < -90.0 || lat > 90.0 {
    return Err(InvalidCoordinate(line_no, "latitude_deg", lat))
  }
  let lon = match parse_double_token(fields[7], line_no, "longitude_deg") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if lon < -180.0 || lon > 180.0 {
    return Err(InvalidCoordinate(line_no, "longitude_deg", lon))
  }
  let tz = match parse_double_token(fields[8], line_no, "time_zone_hr") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tz < -12.0 || tz > 14.0 {
    return Err(InvalidCoordinate(line_no, "time_zone_hr", tz))
  }
  let elev = match parse_double_token(fields[9], line_no, "elevation_m") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if elev < -1000.0 || elev > 9000.0 {
    return Err(InvalidCoordinate(line_no, "elevation_m", elev))
  }
  Ok({
    city: fields[1],
    state_province: fields[2],
    country: fields[3],
    data_source: fields[4],
    wmo_number: fields[5],
    latitude_deg: lat,
    longitude_deg: lon,
    time_zone_hr: tz,
    elevation_m: elev,
  })
}

///|
fn parse_design_conditions_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwDesignConditions, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line_no, 2, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "DESIGN CONDITIONS" {
    return Err(
      MalformedHeader(
        line_no,
        "DESIGN CONDITIONS",
        "Found tag '" + fields[0] + "'",
      ),
    )
  }
  let count = match parse_int_token(fields[1], line_no, "design_cond_count") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if count < 0 {
    return Err(
      MalformedHeader(line_no, "DESIGN CONDITIONS", "Count cannot be negative"),
    )
  }
  if count == 0 {
    return Ok({ count: 0, source_name: "", raw_tokens: [], })
  }
  if fields.length() < 3 {
    return Err(InvalidFieldCount(line_no, 3, fields.length()))
  }
  let raw_tokens : Array[String] = []
  for i in 3..<fields.length() {
    raw_tokens.push(fields[i])
  }
  Ok({ count, source_name: fields[2], raw_tokens, })
}

///|
fn parse_typical_extreme_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwTypicalExtremePeriods, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line_no, 2, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "TYPICAL/EXTREME PERIODS" {
    return Err(
      MalformedHeader(
        line_no,
        "TYPICAL/EXTREME PERIODS",
        "Found tag '" + fields[0] + "'",
      ),
    )
  }
  let count = match
    parse_int_token(fields[1], line_no, "typical_period_count") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if count < 0 {
    return Err(
      MalformedHeader(
        line_no, "TYPICAL/EXTREME PERIODS", "Period count cannot be negative",
      ),
    )
  }
  let needed = 2 + count * 4
  if fields.length() < needed {
    return Err(InvalidFieldCount(line_no, needed, fields.length()))
  }
  let periods : Array[EpwTypicalExtremePeriod] = []
  for i in 0..<count {
    let base = 2 + i * 4
    periods.push({
      name: fields[base],
      period_type: fields[base + 1],
      start_date: fields[base + 2],
      end_date: fields[base + 3],
    })
  }
  Ok({ periods, })
}

///|
fn parse_ground_temperatures_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwGroundTemperatures, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line_no, 2, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "GROUND TEMPERATURES" {
    return Err(
      MalformedHeader(
        line_no,
        "GROUND TEMPERATURES",
        "Found tag '" + fields[0] + "'",
      ),
    )
  }
  let count = match parse_int_token(fields[1], line_no, "ground_depth_count") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if count < 0 {
    return Err(
      MalformedHeader(
        line_no, "GROUND TEMPERATURES", "Ground depth count cannot be negative",
      ),
    )
  }
  let needed = 2 + count * 16
  if fields.length() < needed {
    return Err(InvalidFieldCount(line_no, needed, fields.length()))
  }
  let depths : Array[EpwGroundTemperatureDepth] = []
  for i in 0..<count {
    let base = 2 + i * 16
    let depth_m = match
      parse_double_token(fields[base], line_no, "ground_depth_m") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if depth_m < 0.0 {
      return Err(
        MalformedHeader(
          line_no, "GROUND TEMPERATURES", "Ground depth cannot be negative",
        ),
      )
    }
    let cond = match
      parse_optional_double_token(
        fields[base + 1],
        line_no,
        "ground_conductivity",
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let dens = match
      parse_optional_double_token(fields[base + 2], line_no, "ground_density") {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let sh = match
      parse_optional_double_token(
        fields[base + 3],
        line_no,
        "ground_specific_heat",
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let monthly : Array[Double] = []
    for m in 0..<12 {
      let tv = match
        parse_double_token(
          fields[base + 4 + m],
          line_no,
          "ground_monthly_temp_c",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      monthly.push(tv)
    }
    depths.push({
      depth_m,
      conductivity_w_mk: cond,
      density_kg_m3: dens,
      specific_heat_j_kgk: sh,
      monthly_temp_c: monthly,
    })
  }
  Ok({ depths, })
}

///|
fn parse_holidays_dst_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwHolidaysDaylightSavings, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line_no, 5, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "HOLIDAYS/DAYLIGHT SAVINGS" {
    return Err(
      MalformedHeader(
        line_no,
        "HOLIDAYS/DAYLIGHT SAVINGS",
        "Found tag '" + fields[0] + "'",
      ),
    )
  }
  let leap_tag = ascii_to_upper(fields[1])
  let leap_year_observed = if leap_tag == "YES" {
    true
  } else if leap_tag == "NO" {
    false
  } else {
    return Err(
      MalformedHeader(
        line_no,
        "HOLIDAYS/DAYLIGHT SAVINGS",
        "LeapYearObserved must be 'Yes' or 'No', got '" + fields[1] + "'",
      ),
    )
  }
  let num_holidays = match parse_int_token(fields[4], line_no, "num_holidays") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if num_holidays < 0 {
    return Err(
      MalformedHeader(
        line_no, "HOLIDAYS/DAYLIGHT SAVINGS", "Holiday count cannot be negative",
      ),
    )
  }
  let needed = 5 + num_holidays * 2
  if fields.length() < needed {
    return Err(InvalidFieldCount(line_no, needed, fields.length()))
  }
  let holidays : Array[EpwHoliday] = []
  for i in 0..<num_holidays {
    let base = 5 + i * 2
    holidays.push({ name: fields[base], date_spec: fields[base + 1], })
  }
  Ok({ leap_year_observed, dst_start: fields[2], dst_end: fields[3], holidays, })
}

///|
fn parse_comment_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
  expected_tag : String,
) -> Result[String, EpwError] {
  let mut comma_pos = -1
  for i in start..<end {
    if text[i].to_int() == 44 {
      comma_pos = i
      break
    }
  }
  if comma_pos < 0 {
    let tag = ascii_to_upper(trim_ascii(slice_to_string(text, start, end)))
    if tag != expected_tag {
      return Err(
        MalformedHeader(
          line_no,
          expected_tag,
          "Found tag '" + trim_ascii(slice_to_string(text, start, end)) + "'",
        ),
      )
    }
    return Ok("")
  }
  let (ta, tb) = trim_bounds(text, start, comma_pos)
  let tag = ascii_to_upper(slice_to_string(text, ta, tb))
  if tag != expected_tag {
    return Err(
      MalformedHeader(
        line_no,
        expected_tag,
        "Found tag '" + slice_to_string(text, ta, tb) + "'",
      ),
    )
  }
  Ok(slice_to_string(text, comma_pos + 1, end))
}

///|
fn parse_data_periods_header(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
) -> Result[EpwDataPeriods, EpwError] {
  let fields = split_csv_fields(text, start, end)
  if fields.length() < 3 {
    return Err(InvalidFieldCount(line_no, 3, fields.length()))
  }
  if ascii_to_upper(fields[0]) != "DATA PERIODS" {
    return Err(
      MalformedHeader(line_no, "DATA PERIODS", "Found tag '" + fields[0] + "'"),
    )
  }
  let num_periods = match parse_int_token(fields[1], line_no, "num_periods") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let records_per_hour = match
    parse_int_token(fields[2], line_no, "records_per_hour") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if num_periods < 1 {
    return Err(
      MalformedHeader(line_no, "DATA PERIODS", "num_periods must be >= 1"),
    )
  }
  if records_per_hour < 1 || records_per_hour > 60 {
    return Err(
      MalformedHeader(
        line_no, "DATA PERIODS", "records_per_hour must be in 1..60",
      ),
    )
  }
  let needed = 3 + num_periods * 4
  if fields.length() < needed {
    return Err(InvalidFieldCount(line_no, needed, fields.length()))
  }
  let periods : Array[EpwDataPeriod] = []
  for i in 0..<num_periods {
    let base = 3 + i * 4
    periods.push({
      name: fields[base],
      start_day_of_week: fields[base + 1],
      start_date: fields[base + 2],
      end_date: fields[base + 3],
    })
  }
  Ok({ records_per_hour, periods, })
}

///|
/// Parse a single 35-column hourly weather row using zero-copy comma span indexing.
fn parse_data_record(
  text : String,
  line_no : Int32,
  start : Int32,
  end : Int32,
  f_starts : FixedArray[Int32],
  f_ends : FixedArray[Int32],
) -> Result[EpwRecord, EpwError] {
  let mut col = 0
  let mut fstart = start
  let mut i = start
  while i < end {
    if text[i].to_int() == 44 {
      if col < 35 {
        f_starts[col] = fstart
        f_ends[col] = i
      }
      col = col + 1
      fstart = i + 1
    }
    i = i + 1
  }
  if col < 35 {
    f_starts[col] = fstart
    f_ends[col] = end
  }
  let total_cols = col + 1
  // Official DOE EnergyPlus .epw requires cols 1..33; cols 34-35 (liquid precipitation depth/qty)
  // are optional in legacy IWEC/TMY2 files and default to official missing sentinels (999.0 / 99.0).
  if total_cols < 33 {
    return Err(InvalidFieldCount(line_no, 35, total_cols))
  }

  let year = match
    parse_int_slice(text, f_starts[0], f_ends[0], line_no, "year") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let month = match
    parse_int_slice(text, f_starts[1], f_ends[1], line_no, "month") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let day = match
    parse_int_slice(text, f_starts[2], f_ends[2], line_no, "day") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let hour = match
    parse_int_slice(text, f_starts[3], f_ends[3], line_no, "hour") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let minute = match
    parse_int_slice(text, f_starts[4], f_ends[4], line_no, "minute") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if year < 1 || year > 9999 || month < 1 || month > 12 {
    return Err(InvalidDate(line_no, year, month, day, hour))
  }
  let max_day = days_in_month(year, month)
  if day < 1 ||
    day > max_day ||
    hour < 1 ||
    hour > 24 ||
    minute < 0 ||
    minute > 60 {
    return Err(InvalidDate(line_no, year, month, day, hour))
  }

  let (ds_a, ds_b) = trim_bounds(text, f_starts[5], f_ends[5])
  let data_source_flags = slice_to_string(text, ds_a, ds_b)

  let dry_bulb_c = match
    parse_double_slice(text, f_starts[6], f_ends[6], line_no, "dry_bulb_c") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dew_point_c = match
    parse_double_slice(text, f_starts[7], f_ends[7], line_no, "dew_point_c") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rel_humidity_pct = match
    parse_double_slice(
      text,
      f_starts[8],
      f_ends[8],
      line_no,
      "rel_humidity_pct",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let atmos_pressure_pa = match
    parse_double_slice(
      text,
      f_starts[9],
      f_ends[9],
      line_no,
      "atmos_pressure_pa",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let extraterrestrial_hor_rad = match
    parse_double_slice(
      text,
      f_starts[10],
      f_ends[10],
      line_no,
      "extraterrestrial_hor_rad",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let extraterrestrial_dir_rad = match
    parse_double_slice(
      text,
      f_starts[11],
      f_ends[11],
      line_no,
      "extraterrestrial_dir_rad",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let hor_ir_rad = match
    parse_double_slice(text, f_starts[12], f_ends[12], line_no, "hor_ir_rad") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ghi_wh_m2 = match
    parse_double_slice(text, f_starts[13], f_ends[13], line_no, "ghi_wh_m2") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dni_wh_m2 = match
    parse_double_slice(text, f_starts[14], f_ends[14], line_no, "dni_wh_m2") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dhi_wh_m2 = match
    parse_double_slice(text, f_starts[15], f_ends[15], line_no, "dhi_wh_m2") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let global_illum = match
    parse_double_slice(text, f_starts[16], f_ends[16], line_no, "global_illum") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let direct_illum = match
    parse_double_slice(text, f_starts[17], f_ends[17], line_no, "direct_illum") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let diffuse_illum = match
    parse_double_slice(text, f_starts[18], f_ends[18], line_no, "diffuse_illum") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let zenith_lum = match
    parse_double_slice(text, f_starts[19], f_ends[19], line_no, "zenith_lum") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let wind_dir_deg = match
    parse_double_slice(text, f_starts[20], f_ends[20], line_no, "wind_dir_deg") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let wind_speed_ms = match
    parse_double_slice(text, f_starts[21], f_ends[21], line_no, "wind_speed_ms") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let total_sky_cover = match
    parse_int_slice(text, f_starts[22], f_ends[22], line_no, "total_sky_cover") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let opaque_sky_cover = match
    parse_int_slice(text, f_starts[23], f_ends[23], line_no, "opaque_sky_cover") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let visibility_km = match
    parse_double_slice(text, f_starts[24], f_ends[24], line_no, "visibility_km") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ceiling_height_m = match
    parse_double_slice(
      text,
      f_starts[25],
      f_ends[25],
      line_no,
      "ceiling_height_m",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let present_weather_obs = match
    parse_int_slice(
      text,
      f_starts[26],
      f_ends[26],
      line_no,
      "present_weather_obs",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (pwc_a, pwc_b) = trim_bounds(text, f_starts[27], f_ends[27])
  let present_weather_codes = slice_to_string(text, pwc_a, pwc_b)

  let precipitable_water_mm = match
    parse_double_slice(
      text,
      f_starts[28],
      f_ends[28],
      line_no,
      "precipitable_water_mm",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let aerosol_opt_depth = match
    parse_double_slice(
      text,
      f_starts[29],
      f_ends[29],
      line_no,
      "aerosol_opt_depth",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let snow_depth_cm = match
    parse_double_slice(text, f_starts[30], f_ends[30], line_no, "snow_depth_cm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let days_since_snow = match
    parse_int_slice(text, f_starts[31], f_ends[31], line_no, "days_since_snow") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let albedo = match
    parse_double_slice(text, f_starts[32], f_ends[32], line_no, "albedo") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let liquid_precip_mm = if total_cols >= 34 {
    let (lp_a, lp_b) = trim_bounds(text, f_starts[33], f_ends[33])
    if lp_a >= lp_b {
      EPW_MISSING_LIQUID_PRECIP_MM
    } else {
      match
        parse_double_slice(
          text,
          f_starts[33],
          f_ends[33],
          line_no,
          "liquid_precip_mm",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
  } else {
    EPW_MISSING_LIQUID_PRECIP_MM
  }
  let liquid_precip_qty_hr = if total_cols >= 35 {
    let (lq_a, lq_b) = trim_bounds(text, f_starts[34], f_ends[34])
    if lq_a >= lq_b {
      EPW_MISSING_LIQUID_PRECIP_HR
    } else {
      match
        parse_double_slice(
          text,
          f_starts[34],
          f_ends[34],
          line_no,
          "liquid_precip_qty_hr",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
  } else {
    EPW_MISSING_LIQUID_PRECIP_HR
  }

  Ok({
    year,
    month,
    day,
    hour,
    minute,
    data_source_flags,
    dry_bulb_c,
    dew_point_c,
    rel_humidity_pct,
    atmos_pressure_pa,
    extraterrestrial_hor_rad,
    extraterrestrial_dir_rad,
    hor_ir_rad,
    ghi_wh_m2,
    dni_wh_m2,
    dhi_wh_m2,
    global_illum,
    direct_illum,
    diffuse_illum,
    zenith_lum,
    wind_dir_deg,
    wind_speed_ms,
    total_sky_cover,
    opaque_sky_cover,
    visibility_km,
    ceiling_height_m,
    present_weather_obs,
    present_weather_codes,
    precipitable_water_mm,
    aerosol_opt_depth,
    snow_depth_cm,
    days_since_snow,
    albedo,
    liquid_precip_mm,
    liquid_precip_qty_hr,
  })
}

///|
/// Parse a U.S. DOE EnergyPlus Weather (`.epw`) text document fail-closed with 1-based line diagnostics.
/// Handles UTF-8 BOM and CRLF/LF line endings cleanly; validates all 8 headers and all 35 hourly columns.
pub fn parse_epw(raw : String) -> Result[EpwDocument, EpwError] {
  if raw.length() == 0 {
    return Err(EmptyInput)
  }
  let lines = scan_line_ranges(raw)
  if lines.length() == 0 {
    return Err(EmptyInput)
  }
  let mut all_blank = true
  for i in 0..<lines.length() {
    let (_, a, b) = lines[i]
    if !is_blank_range(raw, a, b) {
      all_blank = false
      break
    }
  }
  if all_blank {
    return Err(EmptyInput)
  }
  if lines.length() < 9 {
    return Err(
      MalformedHeader(
        lines.length(),
        "8 EPW header lines + >=1 data record",
        "Found only " + lines.length().to_string() + " lines",
      ),
    )
  }

  let (l1, s1, e1) = lines[0]
  let location = match parse_location_header(raw, l1, s1, e1) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l2, s2, e2) = lines[1]
  let design_conditions = match
    parse_design_conditions_header(raw, l2, s2, e2) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l3, s3, e3) = lines[2]
  let typical_extreme_periods = match
    parse_typical_extreme_header(raw, l3, s3, e3) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l4, s4, e4) = lines[3]
  let ground_temperatures = match
    parse_ground_temperatures_header(raw, l4, s4, e4) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l5, s5, e5) = lines[4]
  let holidays_dst = match parse_holidays_dst_header(raw, l5, s5, e5) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l6, s6, e6) = lines[5]
  let comments_1 = match parse_comment_header(raw, l6, s6, e6, "COMMENTS 1") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l7, s7, e7) = lines[6]
  let comments_2 = match parse_comment_header(raw, l7, s7, e7, "COMMENTS 2") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (l8, s8, e8) = lines[7]
  let data_periods = match parse_data_periods_header(raw, l8, s8, e8) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // Trim trailing blank lines at EOF only; fail closed on blank rows inside data section
  let mut last_data_idx = lines.length() - 1
  while last_data_idx >= 8 {
    let (_, a, b) = lines[last_data_idx]
    if is_blank_range(raw, a, b) {
      last_data_idx = last_data_idx - 1
    } else {
      break
    }
  }
  if last_data_idx < 8 {
    return Err(
      MalformedHeader(
        9, "DATA RECORDS", "EPW file contains zero hourly records",
      ),
    )
  }

  let rec_count = last_data_idx - 8 + 1
  let records : Array[EpwRecord] = Array(capacity=rec_count)
  let f_starts : FixedArray[Int32] = FixedArray::make(35, 0)
  let f_ends : FixedArray[Int32] = FixedArray::make(35, 0)
  for idx in 8..<=last_data_idx {
    let (lno, a, b) = lines[idx]
    if is_blank_range(raw, a, b) {
      return Err(InvalidFieldCount(lno, 35, 0))
    }
    match parse_data_record(raw, lno, a, b, f_starts, f_ends) {
      Ok(rec) => records.push(rec)
      Err(e) => return Err(e)
    }
  }

  Ok({
    location,
    design_conditions,
    typical_extreme_periods,
    ground_temperatures,
    holidays_dst,
    comments_1,
    comments_2,
    data_periods,
    records,
  })
}

///|
fn decode_strict_utf8_bytes(
  data : Bytes,
  start : Int32,
) -> Result[String, EpwError] {
  let n = data.length()
  let sb = StringBuilder(capacity=if n > start { n - start } else { 0 })
  let mut i = start
  while i < n {
    let b0 = data[i].to_int()
    if b0 == 0 {
      return Err(
        InvalidEncoding(
          "Embedded NUL byte (0x00) at byte offset " + i.to_string(),
        ),
      )
    } else if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n {
        return Err(
          InvalidEncoding(
            "Truncated 2-byte UTF-8 sequence at byte offset " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid UTF-8 continuation byte at byte offset " +
            (i + 1).to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= n {
        return Err(
          InvalidEncoding(
            "Truncated 3-byte UTF-8 sequence at byte offset " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid 3-byte UTF-8 continuation at byte offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xE0 && b1 < 0xA0 {
        return Err(
          InvalidEncoding(
            "Overlong 3-byte UTF-8 sequence at byte offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xED && b1 >= 0xA0 {
        return Err(
          InvalidEncoding(
            "UTF-16 surrogate code point encoded in UTF-8 at byte offset " +
            i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= n {
        return Err(
          InvalidEncoding(
            "Truncated 4-byte UTF-8 sequence at byte offset " + i.to_string(),
          ),
        )
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      let b3 = data[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "Invalid 4-byte UTF-8 continuation at byte offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xF0 && b1 < 0x90 {
        return Err(
          InvalidEncoding(
            "Overlong 4-byte UTF-8 sequence at byte offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xF4 && b1 > 0x8F {
        return Err(
          InvalidEncoding(
            "Code point exceeds U+10FFFF at byte offset " + i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else {
      return Err(
        InvalidEncoding(
          "Invalid UTF-8 lead byte at byte offset " + i.to_string(),
        ),
      )
    }
  }
  Ok(sb.to_string())
}

///|
fn decode_strict_utf16_bytes(
  data : Bytes,
  little_endian : Bool,
) -> Result[String, EpwError] {
  let n = data.length()
  if (n - 2) % 2 != 0 {
    return Err(
      InvalidEncoding(
        "Odd byte length (" + n.to_string() + ") for UTF-16 byte stream",
      ),
    )
  }
  let sb = StringBuilder(capacity=(n - 2) / 2)
  let mut i = 2
  while i < n {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let u1 = if little_endian { (b1 << 8) | b0 } else { (b0 << 8) | b1 }
    if u1 == 0 {
      return Err(
        InvalidEncoding(
          "Embedded NUL code unit in UTF-16 stream at byte offset " +
          i.to_string(),
        ),
      )
    } else if u1 >= 0xD800 && u1 <= 0xDBFF {
      if i + 3 >= n {
        return Err(
          InvalidEncoding(
            "Unpaired trailing high surrogate in UTF-16 stream at byte offset " +
            i.to_string(),
          ),
        )
      }
      let c0 = data[i + 2].to_int()
      let c1 = data[i + 3].to_int()
      let u2 = if little_endian { (c1 << 8) | c0 } else { (c0 << 8) | c1 }
      if u2 < 0xDC00 || u2 > 0xDFFF {
        return Err(
          InvalidEncoding(
            "Unpaired high surrogate in UTF-16 stream at byte offset " +
            i.to_string(),
          ),
        )
      }
      let cp = 0x10000 + (((u1 - 0xD800) << 10) | (u2 - 0xDC00))
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else if u1 >= 0xDC00 && u1 <= 0xDFFF {
      return Err(
        InvalidEncoding(
          "Unpaired low surrogate in UTF-16 stream at byte offset " +
          i.to_string(),
        ),
      )
    } else {
      sb.write_char(u1.unsafe_to_char())
      i = i + 2
    }
  }
  Ok(sb.to_string())
}

///|
/// Decode raw `.epw` file bytes handling UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM
/// strictly (fail-closed on invalid UTF-8 sequences, odd UTF-16 length, unpaired surrogates, or NUL bytes).
pub fn decode_epw_bytes(data : Bytes) -> Result[String, EpwError] {
  let n = data.length()
  if n == 0 {
    return Err(EmptyInput)
  }
  if n >= 3 &&
    data[0].to_int() == 0xEF &&
    data[1].to_int() == 0xBB &&
    data[2].to_int() == 0xBF {
    return decode_strict_utf8_bytes(data, 3)
  }
  if n >= 2 && data[0].to_int() == 0xFF && data[1].to_int() == 0xFE {
    return decode_strict_utf16_bytes(data, true)
  }
  if n >= 2 && data[0].to_int() == 0xFE && data[1].to_int() == 0xFF {
    return decode_strict_utf16_bytes(data, false)
  }
  decode_strict_utf8_bytes(data, 0)
}

///|
/// Parse raw U.S. DOE EnergyPlus Weather (`.epw`) bytes across UTF-8, UTF-8 BOM, UTF-16 LE BOM,
/// and UTF-16 BE BOM encodings identically across JS, Wasm-GC, and Native backends.
pub fn parse_epw_bytes(data : Bytes) -> Result[EpwDocument, EpwError] {
  match decode_epw_bytes(data) {
    Err(e) => Err(e)
    Ok(text) => parse_epw(text)
  }
}
