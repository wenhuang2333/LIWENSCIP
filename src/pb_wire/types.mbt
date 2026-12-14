///|
pub const WIRE_VARINT : Int32 = 0

///|
pub const WIRE_I64 : Int32 = 1

///|
pub const WIRE_LEN : Int32 = 2

///|
pub const WIRE_SGROUP : Int32 = 3

///|
pub const WIRE_EGROUP : Int32 = 4

///|
pub const WIRE_I32 : Int32 = 5

///|
pub const MAX_RECURSION_DEPTH : Int32 = 64

///|
/// Errors raised during zero-copy Protobuf wire decoding.
#derive(Eq, @debug.Debug)
pub suberror WireError {
  UnexpectedEof(offset~ : Int32)
  VarintOverflow(offset~ : Int32)
  InvalidWireType(wire_type~ : Int32, offset~ : Int32)
  InvalidFieldNumber(field_number~ : Int32, offset~ : Int32)
  NegativeLength(length~ : Int32, offset~ : Int32)
  LengthExceedsLimit(length~ : Int32, remaining~ : Int32, offset~ : Int32)
  InvalidUtf8(offset~ : Int32)
  RecursionLimitExceeded(depth~ : Int32)
}

///|
pub impl Show for WireError with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}
