///|
fn SymbolGraph::intern_file(
  self : SymbolGraph,
  path : String,
  language : String,
  encoding : @span.PositionEncoding,
) -> FileId {
  match self.file_ids.get(path) {
    Some(fid) => {
      self.file_languages[fid.0] = language
      self.file_encodings[fid.0] = encoding
      fid
    }
    None => {
      let fid = FileId(self.file_paths.length())
      self.file_paths.push(path)
      self.file_languages.push(language)
      self.file_encodings.push(encoding)
      self.file_ids[path] = fid
      fid
    }
  }
}

///|
fn fallback_display_name(raw : String) -> String {
  let parsed = @scip_symbol.parse_symbol(raw) catch { _ => return raw }
  @scip_symbol.short_name(parsed)
}

///|
fn SymbolGraph::intern_sym(self : SymbolGraph, raw : String) -> SymId {
  match self.sym_ids.get(raw) {
    Some(sid) => sid
    None => {
      let sid = SymId(self.sym_names.length())
      self.sym_names.push(raw)
      self.sym_kinds.push(0)
      self.sym_display_names.push(fallback_display_name(raw))
      self.sym_ids[raw] = sid
      sid
    }
  }
}
