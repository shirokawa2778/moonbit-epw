///|
/// FIPS 180-4 SHA-256 round constants `K[0..64]`.
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// Streaming FIPS 180-4 SHA-256 state for zero-copy multi-megabyte `.epw` hashing.
priv struct Sha256State {
  h : FixedArray[UInt32]
  w : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut buf_len : Int32
  mut total_bytes : UInt64
}

///|
fn Sha256State::new() -> Sha256State {
  {
    h: [
      0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
      0x1f83d9abU, 0x5be0cd19U,
    ],
    w: FixedArray::make(64, 0U),
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_bytes: 0UL,
  }
}

///|
fn Sha256State::compress_block(self : Sha256State) -> Unit {
  let w = self.w
  let buf = self.buf
  for i in 0..<16 {
    let j = i * 4
    w[i] = (buf[j].to_int().reinterpret_as_uint() << 24) |
      (buf[j + 1].to_int().reinterpret_as_uint() << 16) |
      (buf[j + 2].to_int().reinterpret_as_uint() << 8) |
      buf[j + 3].to_int().reinterpret_as_uint()
  }
  for i in 16..<64 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }

  let mut a = self.h[0]
  let mut b = self.h[1]
  let mut c = self.h[2]
  let mut d = self.h[3]
  let mut e = self.h[4]
  let mut f = self.h[5]
  let mut g = self.h[6]
  let mut hh = self.h[7]

  for i in 0..<64 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = hh + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj

    hh = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }

  self.h[0] = self.h[0] + a
  self.h[1] = self.h[1] + b
  self.h[2] = self.h[2] + c
  self.h[3] = self.h[3] + d
  self.h[4] = self.h[4] + e
  self.h[5] = self.h[5] + f
  self.h[6] = self.h[6] + g
  self.h[7] = self.h[7] + hh
}

///|
fn Sha256State::push_byte(self : Sha256State, b : Byte) -> Unit {
  self.buf[self.buf_len] = b
  self.buf_len = self.buf_len + 1
  self.total_bytes = self.total_bytes + 1UL
  if self.buf_len == 64 {
    self.compress_block()
    self.buf_len = 0
  }
}

///|
fn Sha256State::finish_hex(self : Sha256State) -> String {
  let bit_len = self.total_bytes * 8UL
  self.buf[self.buf_len] = b'\x80'
  self.buf_len = self.buf_len + 1
  if self.buf_len > 56 {
    while self.buf_len < 64 {
      self.buf[self.buf_len] = b'\x00'
      self.buf_len = self.buf_len + 1
    }
    self.compress_block()
    self.buf_len = 0
  }
  while self.buf_len < 56 {
    self.buf[self.buf_len] = b'\x00'
    self.buf_len = self.buf_len + 1
  }
  self.buf[56] = ((bit_len >> 56) & 0xFFUL).to_byte()
  self.buf[57] = ((bit_len >> 48) & 0xFFUL).to_byte()
  self.buf[58] = ((bit_len >> 40) & 0xFFUL).to_byte()
  self.buf[59] = ((bit_len >> 32) & 0xFFUL).to_byte()
  self.buf[60] = ((bit_len >> 24) & 0xFFUL).to_byte()
  self.buf[61] = ((bit_len >> 16) & 0xFFUL).to_byte()
  self.buf[62] = ((bit_len >> 8) & 0xFFUL).to_byte()
  self.buf[63] = (bit_len & 0xFFUL).to_byte()
  self.compress_block()

  let hex_chars = "0123456789abcdef"
  let sb = StringBuilder(capacity=64)
  for word_idx in 0..<8 {
    let v = self.h[word_idx]
    for shift_idx in 0..<8 {
      let shift = (7 - shift_idx) * 4
      let nib = ((v >> shift) & 0xFU).reinterpret_as_int()
      sb.write_char(hex_chars[nib].to_int().unsafe_to_char())
    }
  }
  sb.to_string()
}

///|
/// Compute the lowercase hexadecimal FIPS 180-4 SHA-256 digest of a raw byte sequence.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  let state = Sha256State::new()
  for i in 0..<data.length() {
    state.push_byte(data[i])
  }
  state.finish_hex()
}

///|
/// Compute the lowercase hexadecimal FIPS 180-4 SHA-256 digest of a UTF-8 encoded string (streaming).
pub fn sha256_string_hex(s : String) -> String {
  let state = Sha256State::new()
  let len = s.length()
  let mut i = 0
  while i < len {
    let cu = s[i].to_int()
    if cu < 0x80 {
      state.push_byte(cu.to_byte())
      i = i + 1
    } else if cu < 0x800 {
      state.push_byte((0xC0 | (cu >> 6)).to_byte())
      state.push_byte((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s[i + 1].to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
        state.push_byte((0xF0 | (cp >> 18)).to_byte())
        state.push_byte((0x80 | ((cp >> 12) & 0x3F)).to_byte())
        state.push_byte((0x80 | ((cp >> 6) & 0x3F)).to_byte())
        state.push_byte((0x80 | (cp & 0x3F)).to_byte())
        i = i + 2
      } else {
        state.push_byte((0xE0 | (cu >> 12)).to_byte())
        state.push_byte((0x80 | ((cu >> 6) & 0x3F)).to_byte())
        state.push_byte((0x80 | (cu & 0x3F)).to_byte())
        i = i + 1
      }
    } else {
      state.push_byte((0xE0 | (cu >> 12)).to_byte())
      state.push_byte((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      state.push_byte((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    }
  }
  state.finish_hex()
}
