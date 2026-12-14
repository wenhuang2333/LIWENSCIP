///|
#derive(Eq, @debug.Debug)
pub(all) struct ToolInfo {
  name : String
  version : String
  arguments : Array[String]
}

///|
pub fn ToolInfo::empty() -> ToolInfo {
  { name: "", version: "", arguments: [], }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Metadata {
  version : Int32
  tool_info : ToolInfo
  project_root : String
  text_document_encoding : Int32
}

///|
pub fn Metadata::empty() -> Metadata {
  {
    version: 0,
    tool_info: ToolInfo::empty(),
    project_root: "",
    text_document_encoding: 1,
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Diagnostic {
  severity : Int32
  code : String
  message : String
  source : String
  tags : Array[Int32]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Occurrence {
  range : @span.ScipRange
  symbol : String
  symbol_roles : SymbolRoles
  override_documentation : Array[String]
  syntax_kind : Int32
  diagnostics : Array[Diagnostic]
  enclosing_range : @span.ScipRange?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Signature {
  language : String
  text : String
  occurrences : Array[Occurrence]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Relationship {
  symbol : String
  is_reference : Bool
  is_implementation : Bool
  is_type_definition : Bool
  is_definition : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SymbolInfo {
  symbol : String
  documentation : Array[String]
  relationships : Array[Relationship]
  kind : Int32
  display_name : String
  signature_documentation : Signature?
  enclosing_symbol : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Document {
  relative_path : String
  language : String
  occurrences : Array[Occurrence]
  symbols : Array[SymbolInfo]
  text : String
  position_encoding : @span.PositionEncoding
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ScipIndex {
  metadata : Metadata
  documents : Array[Document]
  external_symbols : Array[SymbolInfo]
}

///|
#derive(Eq, @debug.Debug)
pub suberror ScipCodecError {
  Wire(@pb_wire.WireError)
  InvalidRangeLength(field_number~ : Int32, length~ : Int32)
}

///|
pub impl Show for ScipCodecError with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
pub(all) struct IndexVisitor {
  on_metadata : (Metadata) -> Unit
  on_document : (Document) -> Unit
  on_external_symbol : (SymbolInfo) -> Unit
}

///|
pub(all) struct EncodeOptions {
  range_format : RangeEncodingMode
}

///|
pub fn EncodeOptions::default() -> EncodeOptions {
  { range_format: Dual, }
}
