///|
test "varint int32 boundary and negative 10-byte roundtrip" {
  let samples = [0, 1, 127, 128, 16384, 2147483647, -1, -42, -2147483648]
  for v in samples {
    let w = @pb_wire.PbWriter::new()
    w.write_int32(v)
    let r = @pb_wire.PbReader::new(w.to_bytes())
    assert_eq(r.read_int32(), v)
    assert_eq(r.is_eof(), true)
  }
}

///|
test "sint32 zigzag roundtrip" {
  for v in [0, 1, -1, 2, -2, 123456, -123456, 2147483647, -2147483648] {
    let w = @pb_wire.PbWriter::new()
    w.write_sint32(v)
    let r = @pb_wire.PbReader::new(w.to_bytes())
    assert_eq(r.read_sint32(), v)
  }
}

///|
test "skip unknown fields across all supported wire types" {
  let w = @pb_wire.PbWriter::new()
  // unknown varint field 99
  w.write_tag(99, @pb_wire.WIRE_VARINT)
  w.write_int32(777)
  // unknown I32 field 98
  w.write_tag(98, @pb_wire.WIRE_I32)
  w.write_fixed32_le(42)
  // known string field 2
  w.write_string_field(2, "hello")
  let r = @pb_wire.PbReader::new(w.to_bytes())
  let mut got = ""
  while !r.is_eof() {
    let (fn_, wt) = r.read_tag()
    if fn_ == 2 && wt == @pb_wire.WIRE_LEN {
      got = r.read_string()
    } else {
      r.skip_field(wt)
    }
  }
  assert_eq(got, "hello")
}

///|
test "error handling on truncated buffer and invalid wire type" {
  let bad_wt = Bytes::from_array([b'\x0B']) // field 1, wire type 3
  let r1 = @pb_wire.PbReader::new(bad_wt)
  let (_, wt) = r1.read_tag()
  let res : Result[Unit, @pb_wire.WireError] = Ok(r1.skip_field(wt)) catch {
    e => Err(e)
  }
  assert_true(res is Err(@pb_wire.InvalidWireType(..)))

  let trunc = Bytes::from_array([b'\x80'])
  let r2 = @pb_wire.PbReader::new(trunc)
  let res2 : Result[UInt64, @pb_wire.WireError] = Ok(r2.read_varint64()) catch {
    e => Err(e)
  }
  assert_true(res2 is Err(@pb_wire.UnexpectedEof(..)))

  // Test remaining() and position() and write_bool_field / write_bytes_field / write_sub_message
  let w = @pb_wire.PbWriter::new()
  w.write_bool_field(1, true)
  w.write_bytes_field(2, b"\x01\x02"[:])
  let scratch = @pb_wire.PbWriter::new()
  w.write_sub_message(3, scratch, fn(sub) { sub.write_int32_field(1, 9) })
  let r3 = @pb_wire.PbReader::new(w.to_bytes())
  assert_eq(r3.position(), 0)
  assert_true(r3.remaining() > 0)
  assert_eq(r3.read_tag(), (1, @pb_wire.WIRE_VARINT))
  assert_eq(r3.read_bool(), true)
  assert_eq(r3.read_tag(), (2, @pb_wire.WIRE_LEN))
  assert_eq(r3.read_bytes_view().length(), 2)
  assert_eq(r3.read_tag(), (3, @pb_wire.WIRE_LEN))
  let sub = r3.read_sub_reader()
  assert_eq(sub.read_tag(), (1, @pb_wire.WIRE_VARINT))
  assert_eq(sub.read_int32(), 9)
}
