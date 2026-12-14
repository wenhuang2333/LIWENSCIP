///|
/// Buffered Protobuf v3 wire writer with reusable scratch staging.
pub struct PbWriter {
  buf : @buffer.Buffer
}

///|
pub fn PbWriter::new(capacity~ : Int32 = 256) -> PbWriter {
  { buf: @buffer.Buffer(capacity~), }
}

///|
pub fn PbWriter::reset(self : PbWriter) -> Unit {
  self.buf.reset()
}

///|
pub fn PbWriter::length(self : PbWriter) -> Int32 {
  self.buf.length()
}

///|
pub fn PbWriter::to_bytes(self : PbWriter) -> Bytes {
  self.buf.to_bytes()
}

///|
pub fn PbWriter::write_varint64(self : PbWriter, val : UInt64) -> Unit {
  let mut v = val
  while v >= 0x80UL {
    self.buf.write_byte(((v & 0x7FUL) | 0x80UL).to_byte())
    v = v >> 7
  }
  self.buf.write_byte(v.to_byte())
}

///|
pub fn PbWriter::write_tag(
  self : PbWriter,
  field_number : Int32,
  wire_type : Int32,
) -> Unit {
  let raw = (field_number << 3) | (wire_type & 7)
  self.write_varint64(raw.reinterpret_as_uint().to_uint64())
}

///|
pub fn PbWriter::write_int32(self : PbWriter, val : Int32) -> Unit {
  // Protobuf encodes negative int32 as 64-bit two's-complement varint (10 bytes)
  self.write_varint64(val.to_int64().reinterpret_as_uint64())
}

///|
pub fn PbWriter::write_sint32(self : PbWriter, val : Int32) -> Unit {
  let u = val.reinterpret_as_uint()
  let zz = if val < 0 { (u << 1) ^ 0xFFFF_FFFFU } else { u << 1 }
  self.write_varint64(zz.to_uint64())
}

///|
pub fn PbWriter::write_int32_field(
  self : PbWriter,
  field_number : Int32,
  val : Int32,
) -> Unit {
  if val != 0 {
    self.write_tag(field_number, WIRE_VARINT)
    self.write_int32(val)
  }
}

///|
pub fn PbWriter::write_bool_field(
  self : PbWriter,
  field_number : Int32,
  val : Bool,
) -> Unit {
  if val {
    self.write_tag(field_number, WIRE_VARINT)
    self.buf.write_byte(b'\x01')
  }
}

///|
pub fn PbWriter::write_bytes_field(
  self : PbWriter,
  field_number : Int32,
  bytes : BytesView,
) -> Unit {
  if bytes.length() > 0 {
    self.write_tag(field_number, WIRE_LEN)
    self.write_int32(bytes.length())
    self.buf.write_bytesview(bytes)
  }
}

///|
pub fn PbWriter::write_string_field(
  self : PbWriter,
  field_number : Int32,
  val : String,
) -> Unit {
  if val.length() > 0 {
    let encoded = @utf8.encode(val)
    self.write_tag(field_number, WIRE_LEN)
    self.write_int32(encoded.length())
    self.buf.write_bytesview(encoded[:])
  }
}

///|
pub fn PbWriter::write_fixed32_le(self : PbWriter, val : Int32) -> Unit {
  self.buf.write_int_le(val)
}

///|
/// Write a nested message rendered by `encode_fn` into `scratch`, reusing memory.
pub fn PbWriter::write_sub_message(
  self : PbWriter,
  field_number : Int32,
  scratch : PbWriter,
  encode_fn : (PbWriter) -> Unit,
  write_empty~ : Bool = false,
) -> Unit {
  scratch.reset()
  encode_fn(scratch)
  let len = scratch.length()
  if len > 0 || write_empty {
    self.write_tag(field_number, WIRE_LEN)
    self.write_int32(len)
    if len > 0 {
      self.buf.write_bytesview(scratch.to_bytes()[:])
    }
  }
}
