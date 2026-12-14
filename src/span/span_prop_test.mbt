///|
test "prop_p2_span_line_index_safe_slicing" {
  @quickcheck.check(count=500U, fn(lines : Array[Int32]) -> Bool {
    let buf = StringBuilder()
    for i = 0; i < lines.length() && i < 12; i = i + 1 {
      if i > 0 {
        buf.write_string(if i % 2 == 0 { "\r\n" } else { "\n" })
      }
      let mode = (lines[i] & 0x7FFF_FFFF) % 4
      match mode {
        0 => buf.write_string("fn alpha() {}")
        1 => buf.write_string("let x = \"中文🚀\"")
        2 => buf.write_string("")
        _ => buf.write_string("  pub struct Node { id : Int }")
      }
    }
    let src = buf.to_string()
    let li = @span.LineIndex::new(src)
    if li.line_count() < 1 {
      return false
    }
    let target_line = li.line_count() - 1
    for enc in [@span.PositionEncoding::Utf8, Utf16, Utf32] {
      let off_end = li.to_utf16_offset(target_line, 999, enc)
      let off_zero = li.to_utf16_offset(target_line, 0, enc)
      if off_end < off_zero || off_end > src.length() {
        return false
      }
      let sliced = li.slice_range(
        {
          start_line: target_line,
          start_char: 0,
          end_line: target_line,
          end_char: 999,
        },
        enc,
      )
      if sliced != li.line_text(target_line) {
        return false
      }
    }
    true
  })
}
