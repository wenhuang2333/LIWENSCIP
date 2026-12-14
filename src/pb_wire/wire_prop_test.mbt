///|
test "prop_p1_varint_roundtrip" {
  @quickcheck.check(count=500U, fn(v : Int32) -> Bool {
    let w = @pb_wire.PbWriter::new()
    w.write_int32(v)
    let r = @pb_wire.PbReader::new(w.to_bytes())
    let decoded = r.read_int32() catch { _ => return false }
    decoded == v && r.is_eof()
  })
}
