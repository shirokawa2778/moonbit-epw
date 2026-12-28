///|
test "wb linear_quantile_sorted matches NumPy linear interpolation exact values" {
  let arr : Array[Double] = [10.0, 20.0, 30.0, 40.0, 50.0]
  assert_true((linear_quantile_sorted(arr, 0.0) - 10.0).abs() < 1.0e-12)
  assert_true((linear_quantile_sorted(arr, 0.25) - 20.0).abs() < 1.0e-12)
  assert_true((linear_quantile_sorted(arr, 0.5) - 30.0).abs() < 1.0e-12)
  assert_true((linear_quantile_sorted(arr, 0.625) - 35.0).abs() < 1.0e-12)
  assert_true((linear_quantile_sorted(arr, 1.0) - 50.0).abs() < 1.0e-12)
}

///|
test "wb next_epw_hour traverses full 8760 non-leap and 8784 leap cycles cleanly" {
  let mut m = 1
  let mut d = 1
  let mut h = 1
  for _ in 0..<8760 {
    let (nm, nd, nh) = next_epw_hour(m, d, h, false)
    m = nm
    d = nd
    h = nh
  }
  assert_eq((m, d, h), (1, 1, 1))

  let mut lm = 1
  let mut ld = 1
  let mut lh = 1
  for _ in 0..<8784 {
    let (nm, nd, nh) = next_epw_hour(lm, ld, lh, true)
    lm = nm
    ld = nd
    lh = nh
  }
  assert_eq((lm, ld, lh), (1, 1, 1))
}

///|
test "wb fmt_fixed avoids -0.0 and xml_escape escapes all 5 XML metacharacters" {
  assert_eq(fmt_fixed(-0.0001, 2), "0.00")
  assert_eq(fmt_fixed(-12.346, 2), "-12.35")
  assert_eq(fmt_fixed(7.5, 0), "8")
  assert_eq(
    xml_escape("a<b>c&\"d\"'e'"),
    "a&lt;b&gt;c&amp;&quot;d&quot;&#39;e&#39;",
  )
}

///|
test "wb parse_double_slice handles leading dot, signed dot, scientific notation, and rejects malformed tokens" {
  assert_true(
    (parse_double_slice(".999", 0, 4, 1, "aod").unwrap() - 0.999).abs() <
    1.0e-12,
  )
  assert_true(
    (parse_double_slice("-.25", 0, 4, 1, "x").unwrap() + 0.25).abs() < 1.0e-12,
  )
  assert_true(
    (parse_double_slice("1.5E-3", 0, 6, 1, "x").unwrap() - 0.0015).abs() <
    1.0e-12,
  )
  assert_true(parse_double_slice("NaN", 0, 3, 1, "x") is Err(_))
  assert_true(parse_double_slice("Infinity", 0, 8, 1, "x") is Err(_))
  assert_true(parse_double_slice("1e", 0, 2, 1, "x") is Err(_))
  assert_true(parse_double_slice(".", 0, 1, 1, "x") is Err(_))
}
