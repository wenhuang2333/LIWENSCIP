///|
/// 0-indexed half-open source range [start, end).
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct ScipRange {
  start_line : Int32
  start_char : Int32
  end_line : Int32
  end_char : Int32
}

///|
/// SCIP Document.position_encoding values.
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) enum PositionEncoding {
  Unspecified
  Utf8
  Utf16
  Utf32
}

///|
pub fn ScipRange::empty() -> ScipRange {
  { start_line: 0, start_char: 0, end_line: 0, end_char: 0, }
}

///|
pub fn ScipRange::is_valid(self : ScipRange) -> Bool {
  self.start_line >= 0 &&
  self.start_char >= 0 &&
  self.end_char >= 0 &&
  (
    self.start_line < self.end_line ||
    (self.start_line == self.end_line && self.start_char <= self.end_char)
  )
}

///|
pub fn ScipRange::is_single_line(self : ScipRange) -> Bool {
  self.start_line == self.end_line
}

///|
/// Return true iff `self` fully encloses `other`.
pub fn ScipRange::contains(self : ScipRange, other : ScipRange) -> Bool {
  let starts_before = self.start_line < other.start_line ||
    (self.start_line == other.start_line && self.start_char <= other.start_char)
  let ends_after = self.end_line > other.end_line ||
    (self.end_line == other.end_line && self.end_char >= other.end_char)
  starts_before && ends_after
}
