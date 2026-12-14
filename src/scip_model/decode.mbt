///|
fn pos_encoding_from_int(v : Int32) -> @span.PositionEncoding {
  match v {
    1 => Utf8
    2 => Utf16
    3 => Utf32
    _ => Unspecified
  }
}

///|
fn parse_packed_range_ints(
  ints : Array[Int32],
  field_number : Int32,
) -> @span.ScipRange raise ScipCodecError {
  match ints.length() {
    3 =>
      {
        start_line: ints[0],
        start_char: ints[1],
        end_line: ints[0],
        end_char: ints[2],
      }
    4 =>
      {
        start_line: ints[0],
        start_char: ints[1],
        end_line: ints[2],
        end_char: ints[3],
      }
    len => raise InvalidRangeLength(field_number~, length=len)
  }
}

///|
fn read_packed_int32_into(
  reader : @pb_wire.PbReader,
  wire_type : Int32,
  out : Array[Int32],
) -> Unit raise ScipCodecError {
  if wire_type == @pb_wire.WIRE_LEN {
    let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
    while !sub.is_eof() {
      let v = sub.read_int32() catch { e => raise Wire(e) }
      out.push(v)
    }
  } else if wire_type == @pb_wire.WIRE_VARINT {
    let v = reader.read_int32() catch { e => raise Wire(e) }
    out.push(v)
  } else {
    reader.skip_field(wire_type) catch {
      e => raise Wire(e)
    }
  }
}

///|
fn decode_single_line_range(
  reader : @pb_wire.PbReader,
) -> @span.ScipRange raise ScipCodecError {
  let mut line = 0
  let mut start_char = 0
  let mut end_char = 0
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 0) => line = reader.read_int32() catch { e => raise Wire(e) }
      (2, 0) => start_char = reader.read_int32() catch { e => raise Wire(e) }
      (3, 0) => end_char = reader.read_int32() catch { e => raise Wire(e) }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { start_line: line, start_char, end_line: line, end_char, }
}

///|
fn decode_multi_line_range(
  reader : @pb_wire.PbReader,
) -> @span.ScipRange raise ScipCodecError {
  let mut start_line = 0
  let mut start_char = 0
  let mut end_line = 0
  let mut end_char = 0
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 0) => start_line = reader.read_int32() catch { e => raise Wire(e) }
      (2, 0) => start_char = reader.read_int32() catch { e => raise Wire(e) }
      (3, 0) => end_line = reader.read_int32() catch { e => raise Wire(e) }
      (4, 0) => end_char = reader.read_int32() catch { e => raise Wire(e) }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { start_line, start_char, end_line, end_char, }
}

///|
fn decode_diagnostic(
  reader : @pb_wire.PbReader,
) -> Diagnostic raise ScipCodecError {
  let mut severity = 0
  let mut code = ""
  let mut message = ""
  let mut source = ""
  let tags : Array[Int32] = []
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 0) => severity = reader.read_int32() catch { e => raise Wire(e) }
      (2, 2) => code = reader.read_string() catch { e => raise Wire(e) }
      (3, 2) => message = reader.read_string() catch { e => raise Wire(e) }
      (4, 2) => source = reader.read_string() catch { e => raise Wire(e) }
      (5, _) => read_packed_int32_into(reader, wt, tags)
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { severity, code, message, source, tags, }
}

///|
fn decode_occurrence(
  reader : @pb_wire.PbReader,
) -> Occurrence raise ScipCodecError {
  let legacy_range_ints : Array[Int32] = []
  let legacy_enc_ints : Array[Int32] = []
  let mut typed_range : @span.ScipRange? = None
  let mut typed_enc : @span.ScipRange? = None
  let mut symbol = ""
  let mut roles = 0
  let override_documentation : Array[String] = []
  let mut syntax_kind = 0
  let diagnostics : Array[Diagnostic] = []

  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, _) => read_packed_int32_into(reader, wt, legacy_range_ints)
      (2, 2) => symbol = reader.read_string() catch { e => raise Wire(e) }
      (3, 0) => roles = reader.read_int32() catch { e => raise Wire(e) }
      (4, 2) =>
        override_documentation.push(
          reader.read_string() catch {
            e => raise Wire(e)
          },
        )
      (5, 0) => syntax_kind = reader.read_int32() catch { e => raise Wire(e) }
      (6, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        diagnostics.push(decode_diagnostic(sub))
      }
      (7, _) => read_packed_int32_into(reader, wt, legacy_enc_ints)
      (8, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        typed_range = Some(decode_single_line_range(sub))
      }
      (9, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        typed_range = Some(decode_multi_line_range(sub))
      }
      (10, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        typed_enc = Some(decode_single_line_range(sub))
      }
      (11, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        typed_enc = Some(decode_multi_line_range(sub))
      }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }

  let range = match typed_range {
    Some(r) => r
    None =>
      if legacy_range_ints.is_empty() {
        @span.ScipRange::empty()
      } else {
        parse_packed_range_ints(legacy_range_ints, 1)
      }
  }
  let enclosing_range = match typed_enc {
    Some(r) => Some(r)
    None =>
      if legacy_enc_ints.is_empty() {
        None
      } else {
        Some(parse_packed_range_ints(legacy_enc_ints, 7))
      }
  }
  {
    range,
    symbol,
    symbol_roles: SymbolRoles(roles),
    override_documentation,
    syntax_kind,
    diagnostics,
    enclosing_range,
  }
}

///|
fn decode_relationship(
  reader : @pb_wire.PbReader,
) -> Relationship raise ScipCodecError {
  let mut symbol = ""
  let mut is_reference = false
  let mut is_implementation = false
  let mut is_type_definition = false
  let mut is_definition = false
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 2) => symbol = reader.read_string() catch { e => raise Wire(e) }
      (2, 0) => is_reference = reader.read_bool() catch { e => raise Wire(e) }
      (3, 0) =>
        is_implementation = reader.read_bool() catch { e => raise Wire(e) }
      (4, 0) =>
        is_type_definition = reader.read_bool() catch { e => raise Wire(e) }
      (5, 0) => is_definition = reader.read_bool() catch { e => raise Wire(e) }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  {
    symbol,
    is_reference,
    is_implementation,
    is_type_definition,
    is_definition,
  }
}

///|
fn decode_signature(
  reader : @pb_wire.PbReader,
) -> Signature raise ScipCodecError {
  let mut language = ""
  let mut text = ""
  let occurrences : Array[Occurrence] = []
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (2, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        occurrences.push(decode_occurrence(sub))
      }
      (4, 2) => language = reader.read_string() catch { e => raise Wire(e) }
      (5, 2) => text = reader.read_string() catch { e => raise Wire(e) }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { language, text, occurrences, }
}

///|
fn decode_symbol_info(
  reader : @pb_wire.PbReader,
) -> SymbolInfo raise ScipCodecError {
  let mut symbol = ""
  let documentation : Array[String] = []
  let relationships : Array[Relationship] = []
  let mut kind = 0
  let mut display_name = ""
  let mut signature_documentation : Signature? = None
  let mut enclosing_symbol = ""
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 2) => symbol = reader.read_string() catch { e => raise Wire(e) }
      (3, 2) =>
        documentation.push(reader.read_string() catch { e => raise Wire(e) })
      (4, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        relationships.push(decode_relationship(sub))
      }
      (5, 0) => kind = reader.read_int32() catch { e => raise Wire(e) }
      (6, 2) => display_name = reader.read_string() catch { e => raise Wire(e) }
      (7, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        signature_documentation = Some(decode_signature(sub))
      }
      (8, 2) =>
        enclosing_symbol = reader.read_string() catch { e => raise Wire(e) }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  {
    symbol,
    documentation,
    relationships,
    kind,
    display_name,
    signature_documentation,
    enclosing_symbol,
  }
}

///|
fn decode_tool_info(
  reader : @pb_wire.PbReader,
) -> ToolInfo raise ScipCodecError {
  let mut name = ""
  let mut version = ""
  let arguments : Array[String] = []
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 2) => name = reader.read_string() catch { e => raise Wire(e) }
      (2, 2) => version = reader.read_string() catch { e => raise Wire(e) }
      (3, 2) =>
        arguments.push(reader.read_string() catch { e => raise Wire(e) })
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { name, version, arguments, }
}

///|
fn decode_metadata(reader : @pb_wire.PbReader) -> Metadata raise ScipCodecError {
  let mut version = 0
  let mut tool_info = ToolInfo::empty()
  let mut project_root = ""
  let mut text_document_encoding = 0
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 0) => version = reader.read_int32() catch { e => raise Wire(e) }
      (2, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        tool_info = decode_tool_info(sub)
      }
      (3, 2) => project_root = reader.read_string() catch { e => raise Wire(e) }
      (4, 0) =>
        text_document_encoding = reader.read_int32() catch {
          e => raise Wire(e)
        }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { version, tool_info, project_root, text_document_encoding, }
}

///|
fn decode_document(reader : @pb_wire.PbReader) -> Document raise ScipCodecError {
  let mut relative_path = ""
  let occurrences : Array[Occurrence] = []
  let symbols : Array[SymbolInfo] = []
  let mut language = ""
  let mut text = ""
  let mut position_encoding = @span.PositionEncoding::Unspecified
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 2) =>
        relative_path = reader.read_string() catch { e => raise Wire(e) }
      (2, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        occurrences.push(decode_occurrence(sub))
      }
      (3, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        symbols.push(decode_symbol_info(sub))
      }
      (4, 2) => language = reader.read_string() catch { e => raise Wire(e) }
      (5, 2) => text = reader.read_string() catch { e => raise Wire(e) }
      (6, 0) => {
        let enc = reader.read_int32() catch { e => raise Wire(e) }
        position_encoding = pos_encoding_from_int(enc)
      }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
  { relative_path, language, occurrences, symbols, text, position_encoding, }
}

///|
/// Stream-decode a `.scip` binary buffer via `visitor` callbacks to avoid holding all documents at once.
pub fn decode_index_streaming(
  data : Bytes,
  visitor : IndexVisitor,
) -> Unit raise ScipCodecError {
  let reader = @pb_wire.PbReader::new(data)
  while !reader.is_eof() {
    let (fn_, wt) = reader.read_tag() catch { e => raise Wire(e) }
    match (fn_, wt) {
      (1, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        (visitor.on_metadata)(decode_metadata(sub))
      }
      (2, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        (visitor.on_document)(decode_document(sub))
      }
      (3, 2) => {
        let sub = reader.read_sub_reader() catch { e => raise Wire(e) }
        (visitor.on_external_symbol)(decode_symbol_info(sub))
      }
      _ => reader.skip_field(wt) catch { e => raise Wire(e) }
    }
  }
}

///|
/// Decode a full `ScipIndex` DOM using the streaming decoder.
pub fn decode_index(data : Bytes) -> ScipIndex raise ScipCodecError {
  let mut metadata = Metadata::empty()
  let documents : Array[Document] = []
  let external_symbols : Array[SymbolInfo] = []
  decode_index_streaming(data, {
    on_metadata: fn(m) { metadata = m },
    on_document: fn(d) { documents.push(d) },
    on_external_symbol: fn(s) { external_symbols.push(s) },
  })
  { metadata, documents, external_symbols, }
}
