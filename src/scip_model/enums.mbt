///|
pub const ROLE_DEFINITION : Int32 = 0x1

///|
pub const ROLE_IMPORT : Int32 = 0x2

///|
pub const ROLE_WRITE_ACCESS : Int32 = 0x4

///|
pub const ROLE_READ_ACCESS : Int32 = 0x8

///|
pub const ROLE_GENERATED : Int32 = 0x10

///|
pub const ROLE_TEST : Int32 = 0x20

///|
pub const ROLE_FORWARD_DEFINITION : Int32 = 0x40

///|
/// Selected canonical `scip.SymbolInformation.Kind` values.
pub const KIND_UNSPECIFIED : Int32 = 0

///|
pub const KIND_CLASS : Int32 = 7

///|
pub const KIND_CONSTANT : Int32 = 8

///|
pub const KIND_CONSTRUCTOR : Int32 = 9

///|
pub const KIND_ENUM : Int32 = 11

///|
pub const KIND_ENUM_MEMBER : Int32 = 12

///|
pub const KIND_FIELD : Int32 = 15

///|
pub const KIND_FUNCTION : Int32 = 17

///|
pub const KIND_INTERFACE : Int32 = 21

///|
pub const KIND_METHOD : Int32 = 26

///|
pub const KIND_MODULE : Int32 = 29

///|
pub const KIND_NAMESPACE : Int32 = 30

///|
pub const KIND_PACKAGE : Int32 = 35

///|
pub const KIND_PROTOCOL : Int32 = 42

///|
pub const KIND_STRUCT : Int32 = 49

///|
pub const KIND_TRAIT : Int32 = 53

///|
pub const KIND_TYPE : Int32 = 54

///|
pub const KIND_TYPE_ALIAS : Int32 = 55

///|
pub const KIND_TYPE_PARAMETER : Int32 = 58

///|
pub const KIND_VARIABLE : Int32 = 61

///|
pub const KIND_ERROR : Int32 = 63

///|
pub const KIND_TRAIT_METHOD : Int32 = 70

///|
#derive(Eq, Hash, @debug.Debug)
pub(all) struct SymbolRoles(Int32)

///|
pub fn SymbolRoles::empty() -> SymbolRoles {
  SymbolRoles(0)
}

///|
pub fn SymbolRoles::has(self : SymbolRoles, flag : Int32) -> Bool {
  (self.0 & flag) != 0
}

///|
pub fn SymbolRoles::is_definition(self : SymbolRoles) -> Bool {
  self.has(ROLE_DEFINITION)
}

///|
pub fn SymbolRoles::is_reference(self : SymbolRoles) -> Bool {
  !self.is_definition()
}

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) enum RangeEncodingMode {
  Dual
  Typed
  LegacyPacked
}
