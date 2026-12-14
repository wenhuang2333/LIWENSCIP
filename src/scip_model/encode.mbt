///|
fn pos_encoding_to_int(enc : @span.PositionEncoding) -> Int32 {
  match enc {
    Unspecified => 0
    Utf8 => 1
    Utf16 => 2
    Utf32 => 3
  }
}

///|
fn write_packed_range(
  w : @pb_wire.PbWriter,
  field_number : Int32,
  r : @span.ScipRange,
  scratch : @pb_wire.PbWriter,
) -> Unit {
  scratch.reset()
  scratch.write_int32(r.start_line)
  scratch.write_int32(r.start_char)
  if r.start_line == r.end_line {
    scratch.write_int32(r.end_char)
  } else {
    scratch.write_int32(r.end_line)
    scratch.write_int32(r.end_char)
  }
  w.write_bytes_field(field_number, scratch.to_bytes()[:])
}

///|
fn write_typed_range(
  w : @pb_wire.PbWriter,
  single_field : Int32,
  multi_field : Int32,
  r : @span.ScipRange,
  scratch : @pb_wire.PbWriter,
) -> Unit {
  if r.is_single_line() {
    w.write_sub_message(
      single_field,
      scratch,
      fn(s) {
        s.write_int32_field(1, r.start_line)
        s.write_int32_field(2, r.start_char)
        s.write_int32_field(3, r.end_char)
      },
      write_empty=true,
    )
  } else {
    w.write_sub_message(
      multi_field,
      scratch,
      fn(s) {
        s.write_int32_field(1, r.start_line)
        s.write_int32_field(2, r.start_char)
        s.write_int32_field(3, r.end_line)
        s.write_int32_field(4, r.end_char)
      },
      write_empty=true,
    )
  }
}

///|
fn encode_range_into(
  w : @pb_wire.PbWriter,
  legacy_field : Int32,
  single_field : Int32,
  multi_field : Int32,
  r : @span.ScipRange,
  mode : RangeEncodingMode,
  scratch : @pb_wire.PbWriter,
) -> Unit {
  match mode {
    LegacyPacked => write_packed_range(w, legacy_field, r, scratch)
    Typed => write_typed_range(w, single_field, multi_field, r, scratch)
    Dual => {
      write_packed_range(w, legacy_field, r, scratch)
      write_typed_range(w, single_field, multi_field, r, scratch)
    }
  }
}

///|
fn encode_diagnostic(
  w : @pb_wire.PbWriter,
  d : Diagnostic,
  scratch : @pb_wire.PbWriter,
) -> Unit {
  w.write_int32_field(1, d.severity)
  w.write_string_field(2, d.code)
  w.write_string_field(3, d.message)
  w.write_string_field(4, d.source)
  if !d.tags.is_empty() {
    scratch.reset()
    for t in d.tags {
      scratch.write_int32(t)
    }
    w.write_bytes_field(5, scratch.to_bytes()[:])
  }
}

///|
fn encode_occurrence(
  w : @pb_wire.PbWriter,
  occ : Occurrence,
  mode : RangeEncodingMode,
  scratch : @pb_wire.PbWriter,
) -> Unit {
  encode_range_into(w, 1, 8, 9, occ.range, mode, scratch)
  w.write_string_field(2, occ.symbol)
  w.write_int32_field(3, occ.symbol_roles.0)
  for doc in occ.override_documentation {
    w.write_string_field(4, doc)
  }
  w.write_int32_field(5, occ.syntax_kind)
  let diag_scratch = @pb_wire.PbWriter::new(capacity=64)
  for diag in occ.diagnostics {
    w.write_sub_message(6, scratch, fn(sub) {
      encode_diagnostic(sub, diag, diag_scratch)
    })
  }
  if occ.enclosing_range is Some(er) {
    encode_range_into(w, 7, 10, 11, er, mode, scratch)
  }
}

///|
fn encode_relationship(w : @pb_wire.PbWriter, rel : Relationship) -> Unit {
  w.write_string_field(1, rel.symbol)
  w.write_bool_field(2, rel.is_reference)
  w.write_bool_field(3, rel.is_implementation)
  w.write_bool_field(4, rel.is_type_definition)
  w.write_bool_field(5, rel.is_definition)
}

///|
fn encode_signature(
  w : @pb_wire.PbWriter,
  sig : Signature,
  mode : RangeEncodingMode,
) -> Unit {
  let occ_scratch = @pb_wire.PbWriter::new(capacity=128)
  let inner_scratch = @pb_wire.PbWriter::new(capacity=64)
  for occ in sig.occurrences {
    w.write_sub_message(2, occ_scratch, fn(sub) {
      encode_occurrence(sub, occ, mode, inner_scratch)
    })
  }
  w.write_string_field(4, sig.language)
  w.write_string_field(5, sig.text)
}

///|
fn encode_symbol_info(
  w : @pb_wire.PbWriter,
  info : SymbolInfo,
  mode : RangeEncodingMode,
) -> Unit {
  w.write_string_field(1, info.symbol)
  for d in info.documentation {
    w.write_string_field(3, d)
  }
  let scratch = @pb_wire.PbWriter::new(capacity=128)
  for rel in info.relationships {
    w.write_sub_message(4, scratch, fn(sub) { encode_relationship(sub, rel) })
  }
  w.write_int32_field(5, info.kind)
  w.write_string_field(6, info.display_name)
  if info.signature_documentation is Some(sig) {
    w.write_sub_message(7, scratch, fn(sub) { encode_signature(sub, sig, mode) })
  }
  w.write_string_field(8, info.enclosing_symbol)
}

///|
fn encode_metadata(w : @pb_wire.PbWriter, meta : Metadata) -> Unit {
  w.write_int32_field(1, meta.version)
  let scratch = @pb_wire.PbWriter::new(capacity=64)
  w.write_sub_message(2, scratch, fn(sub) {
    sub.write_string_field(1, meta.tool_info.name)
    sub.write_string_field(2, meta.tool_info.version)
    for arg in meta.tool_info.arguments {
      sub.write_string_field(3, arg)
    }
  })
  w.write_string_field(3, meta.project_root)
  w.write_int32_field(4, meta.text_document_encoding)
}

///|
fn encode_document(
  w : @pb_wire.PbWriter,
  doc : Document,
  mode : RangeEncodingMode,
) -> Unit {
  w.write_string_field(1, doc.relative_path)
  let occ_scratch = @pb_wire.PbWriter::new(capacity=128)
  let inner_scratch = @pb_wire.PbWriter::new(capacity=64)
  for occ in doc.occurrences {
    w.write_sub_message(2, occ_scratch, fn(sub) {
      encode_occurrence(sub, occ, mode, inner_scratch)
    })
  }
  let sym_scratch = @pb_wire.PbWriter::new(capacity=128)
  for sym in doc.symbols {
    w.write_sub_message(3, sym_scratch, fn(sub) {
      encode_symbol_info(sub, sym, mode)
    })
  }
  w.write_string_field(4, doc.language)
  w.write_string_field(5, doc.text)
  w.write_int32_field(6, pos_encoding_to_int(doc.position_encoding))
}

///|
/// Encode a complete `ScipIndex` to standard `.scip` Protobuf bytes.
pub fn encode_index(
  index : ScipIndex,
  options~ : EncodeOptions = EncodeOptions::default(),
) -> Bytes {
  let w = @pb_wire.PbWriter::new(capacity=4096)
  let scratch = @pb_wire.PbWriter::new(capacity=1024)
  w.write_sub_message(
    1,
    scratch,
    fn(sub) { encode_metadata(sub, index.metadata) },
    write_empty=true,
  )
  for doc in index.documents {
    w.write_sub_message(2, scratch, fn(sub) {
      encode_document(sub, doc, options.range_format)
    })
  }
  for ext in index.external_symbols {
    w.write_sub_message(3, scratch, fn(sub) {
      encode_symbol_info(sub, ext, options.range_format)
    })
  }
  w.to_bytes()
}
