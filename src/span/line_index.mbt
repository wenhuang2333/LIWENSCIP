///|
/// Precomputed line boundaries for O(1) line access and UTF-8/16/32 column conversion.
pub struct LineIndex {
  source : String
  line_starts : Array[Int32]
  line_ends : Array[Int32]
  ascii_only : Array[Bool]
}

///|
pub fn LineIndex::new(source : String) -> LineIndex {
  let line_starts : Array[Int32] = [0]
  let line_ends : Array[Int32] = []
  let ascii_only : Array[Bool] = []
  let mut cur_ascii = true
  let n = source.length()
  let mut i = 0
  while i < n {
    let cu = source.at(i).to_int()
    if cu == 0x0A {
      let end_idx = if i > line_starts[line_starts.length() - 1] &&
        source.at(i - 1).to_int() == 0x0D {
        i - 1
      } else {
        i
      }
      line_ends.push(end_idx)
      ascii_only.push(cur_ascii)
      line_starts.push(i + 1)
      cur_ascii = true
    } else if cu >= 0x80 {
      cur_ascii = false
    }
    i += 1
  }
  let last_start = line_starts[line_starts.length() - 1]
  let last_end = if n > last_start && source.at(n - 1).to_int() == 0x0D {
    n - 1
  } else {
    n
  }
  line_ends.push(last_end)
  ascii_only.push(cur_ascii)
  { source, line_starts, line_ends, ascii_only, }
}

///|
pub fn LineIndex::line_count(self : LineIndex) -> Int32 {
  self.line_starts.length()
}

///|
pub fn LineIndex::line_text(self : LineIndex, line : Int32) -> String {
  if line < 0 || line >= self.line_starts.length() {
    return ""
  }
  self.source
  .clamped_view(start=self.line_starts[line], end=self.line_ends[line])
  .to_owned()
}

///|
/// Convert a SCIP column on `line` under `encoding` to a UTF-16 code unit offset within `self.source`.
pub fn LineIndex::to_utf16_offset(
  self : LineIndex,
  line : Int32,
  col : Int32,
  encoding : PositionEncoding,
) -> Int32 {
  if line < 0 {
    return 0
  }
  if line >= self.line_starts.length() {
    return self.source.length()
  }
  let start = self.line_starts[line]
  let end = self.line_ends[line]
  let safe_col = if col < 0 { 0 } else { col }
  if self.ascii_only[line] {
    let off = start + safe_col
    return if off > end { end } else { off }
  }
  match encoding {
    Utf16 => {
      let off = start + safe_col
      if off > end {
        end
      } else {
        off
      }
    }
    Utf32 => {
      let mut off = start
      let mut cp = 0
      while off < end && cp < safe_col {
        let cu = self.source.at(off).to_int()
        let step = if cu >= 0xD800 && cu <= 0xDBFF && off + 1 < end {
          let next_cu = self.source.at(off + 1).to_int()
          if next_cu >= 0xDC00 && next_cu <= 0xDFFF {
            2
          } else {
            1
          }
        } else {
          1
        }
        off += step
        cp += 1
      }
      off
    }
    Utf8 | Unspecified => {
      let mut off = start
      let mut bytes = 0
      while off < end && bytes < safe_col {
        let cu = self.source.at(off).to_int()
        if cu >= 0xD800 && cu <= 0xDBFF && off + 1 < end {
          let next_cu = self.source.at(off + 1).to_int()
          if next_cu >= 0xDC00 && next_cu <= 0xDFFF {
            if bytes + 4 > safe_col {
              break
            }
            bytes += 4
            off += 2
            continue
          }
        }
        let b_step = if cu < 0x80 { 1 } else if cu < 0x800 { 2 } else { 3 }
        if bytes + b_step > safe_col {
          break
        }
        bytes += b_step
        off += 1
      }
      off
    }
  }
}

///|
/// Slice source substring corresponding to `range` under `encoding`.
pub fn LineIndex::slice_range(
  self : LineIndex,
  range : ScipRange,
  encoding : PositionEncoding,
) -> String {
  if !range.is_valid() {
    return ""
  }
  let s = self.to_utf16_offset(range.start_line, range.start_char, encoding)
  let e = self.to_utf16_offset(range.end_line, range.end_char, encoding)
  if e <= s {
    return ""
  }
  self.source.clamped_view(start=s, end=e).to_owned()
}
