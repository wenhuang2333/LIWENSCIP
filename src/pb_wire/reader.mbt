///|
/// Zero-copy cursor reader over a Protobuf wire buffer.
pub struct PbReader {
  buf : Bytes
  mut pos : Int32
  limit : Int32
  depth : Int32
}

///|
/// Create a reader over the full `buf`.
pub fn PbReader::new(buf : Bytes) -> PbReader {
  { buf, pos: 0, limit: buf.length(), depth: 0, }
}

///|
/// Check whether the cursor reached the end of its window.
pub fn PbReader::is_eof(self : PbReader) -> Bool {
  self.pos >= self.limit
}

///|
/// Return remaining unread bytes inside the current window.
pub fn PbReader::remaining(self : PbReader) -> Int32 {
  self.limit - self.pos
}

///|
/// Return current byte offset in the underlying `Bytes`.
pub fn PbReader::position(self : PbReader) -> Int32 {
  self.pos
}

///|
/// Decode an unsigned 64-bit LEB128 varint (handles 10-byte negative int32).
pub fn PbReader::read_varint64(self : PbReader) -> UInt64 raise WireError {
  let mut result : UInt64 = 0UL
  let mut shift = 0
  while shift < 64 {
    if self.pos >= self.limit {
      raise UnexpectedEof(offset=self.pos)
    }
    let b = self.buf[self.pos].to_int()
    self.pos += 1
    if shift == 63 && b > 1 {
      raise VarintOverflow(offset=self.pos - 1)
    }
    result = result | ((b & 0x7F).to_uint64() << shift)
    if (b & 0x80) == 0 {
      return result
    }
    shift += 7
  }
  raise VarintOverflow(offset=self.pos)
}

///|
/// Decode `(field_number, wire_type)` tag pair.
pub fn PbReader::read_tag(self : PbReader) -> (Int32, Int32) raise WireError {
  let offset = self.pos
  let raw = self.read_varint64().to_uint()
  let field_number = (raw >> 3).reinterpret_as_int()
  let wire_type = (raw & 7U).reinterpret_as_int()
  if field_number <= 0 {
    raise InvalidFieldNumber(field_number~, offset~)
  }
  (field_number, wire_type)
}

///|
/// Decode a standard Protobuf `int32` (two's-complement 64-bit truncated to 32-bit).
pub fn PbReader::read_int32(self : PbReader) -> Int32 raise WireError {
  self.read_varint64().to_uint().reinterpret_as_int()
}

///|
/// Decode a Protobuf `bool`.
pub fn PbReader::read_bool(self : PbReader) -> Bool raise WireError {
  self.read_varint64() != 0UL
}

///|
/// Decode ZigZag-encoded `sint32`.
pub fn PbReader::read_sint32(self : PbReader) -> Int32 raise WireError {
  let u = self.read_varint64().to_uint()
  ((u >> 1) ^ (0U - (u & 1U))).reinterpret_as_int()
}

///|
/// Read a length-delimited `BytesView` without copying.
pub fn PbReader::read_bytes_view(self : PbReader) -> BytesView raise WireError {
  let offset = self.pos
  let len = self.read_int32()
  if len < 0 {
    raise NegativeLength(length=len, offset~)
  }
  if len > self.remaining() {
    raise LengthExceedsLimit(length=len, remaining=self.remaining(), offset~)
  }
  let start = self.pos
  self.pos += len
  self.buf[start:self.pos]
}

///|
/// Read and validate a UTF-8 `String` field.
pub fn PbReader::read_string(self : PbReader) -> String raise WireError {
  let offset = self.pos
  let view = self.read_bytes_view()
  @utf8.decode(view) catch {
    _ => raise InvalidUtf8(offset~)
  }
}

///|
/// Create a bounded child reader for an embedded message without copying.
pub fn PbReader::read_sub_reader(self : PbReader) -> PbReader raise WireError {
  if self.depth >= MAX_RECURSION_DEPTH {
    raise RecursionLimitExceeded(depth=self.depth + 1)
  }
  let offset = self.pos
  let len = self.read_int32()
  if len < 0 {
    raise NegativeLength(length=len, offset~)
  }
  if len > self.remaining() {
    raise LengthExceedsLimit(length=len, remaining=self.remaining(), offset~)
  }
  let start = self.pos
  self.pos += len
  { buf: self.buf, pos: start, limit: self.pos, depth: self.depth + 1, }
}

///|
/// Skip an unknown field cleanly for forward compatibility.
pub fn PbReader::skip_field(
  self : PbReader,
  wire_type : Int32,
) -> Unit raise WireError {
  match wire_type {
    0 => ignore(self.read_varint64())
    1 => {
      if self.remaining() < 8 {
        raise UnexpectedEof(offset=self.pos)
      }
      self.pos += 8
    }
    2 => ignore(self.read_bytes_view())
    5 => {
      if self.remaining() < 4 {
        raise UnexpectedEof(offset=self.pos)
      }
      self.pos += 4
    }
    _ => raise InvalidWireType(wire_type~, offset=self.pos)
  }
}
