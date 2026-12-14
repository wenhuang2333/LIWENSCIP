///|
test "range validity and containment" {
  let outer : @span.ScipRange = {
    start_line: 1,
    start_char: 0,
    end_line: 10,
    end_char: 1,
  }
  let inner : @span.ScipRange = {
    start_line: 3,
    start_char: 2,
    end_line: 3,
    end_char: 8,
  }
  assert_true(outer.is_valid())
  assert_true(inner.is_single_line())
  assert_true(outer.contains(inner))
  assert_false(inner.contains(outer))
  assert_true(@span.ScipRange::empty().is_valid())
}

///|
test "line index UTF-8, UTF-16, UTF-32 column conversion with CJK and emoji" {
  // Line 0: ASCII "fn foo()"
  // Line 1: "let s = \"🚀 中\"" -> '🚀' (4 UTF-8 bytes, 2 UTF-16 cu, 1 UTF-32 cp)
  let src = "fn foo()\r\nlet s = \"🚀 中\""
  let idx = @span.LineIndex::new(src)
  assert_eq(idx.line_count(), 2)
  assert_eq(idx.line_text(0), "fn foo()")
  // In line 1: "let s = \"" is 9 ASCII chars. Then 🚀 (UTF-8: 9..13, UTF-16: 9..11, UTF-32: 9..10)
  // Then ' ' and '中':
  // UTF-8: 🚀=9..13, ' '=13..14, 中=14..17
  // UTF-16: 🚀=9..11, ' '=11..12, 中=12..13
  // UTF-32: 🚀=9..10, ' '=10..11, 中=11..12
  assert_eq(
    idx.slice_range(
      { start_line: 1, start_char: 9, end_line: 1, end_char: 17, },
      Utf8,
    ),
    "🚀 中",
  )
  assert_eq(
    idx.slice_range(
      { start_line: 1, start_char: 9, end_line: 1, end_char: 13, },
      Utf16,
    ),
    "🚀 中",
  )
  assert_eq(
    idx.slice_range(
      { start_line: 1, start_char: 9, end_line: 1, end_char: 12, },
      Utf32,
    ),
    "🚀 中",
  )
}
