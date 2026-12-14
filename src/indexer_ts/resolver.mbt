///|
#derive(Eq, @debug.Debug)
pub(all) struct FallbackFileInput {
  relative_path : String
  language : FallbackLanguage
  content : String
}

///|
/// Create a reusable Tree-sitter parser instance (language tables plugged in at runtime).
pub fn create_parser() -> @treesitter.Parser {
  @treesitter.Parser::new()
}

///|
/// Normalize relative import specifier against `from_file` POSIX path.
pub fn resolve_relative_import(from_file : String, spec : String) -> String? {
  if !spec.has_prefix(".") {
    return None
  }
  let dir_parts : Array[String] = []
  match from_file.rev_find("/") {
    Some(idx) => {
      let dir = from_file.clamped_view(start=0, end=idx).to_owned()
      for p in dir.split("/") {
        let s = p.to_owned()
        if !s.is_empty() && s != "." {
          dir_parts.push(s)
        }
      }
    }
    None => ()
  }
  for seg in spec.split("/") {
    let s = seg.to_owned()
    if s.is_empty() || s == "." {
      continue
    } else if s == ".." {
      if dir_parts.is_empty() {
        return None
      }
      ignore(dir_parts.pop())
    } else {
      dir_parts.push(s)
    }
  }
  Some(dir_parts.join("/"))
}

///|
/// Index a fallback source file into a valid SCIP `Document`.
pub fn index_fallback_file(
  file : FallbackFileInput,
  profile : LangProfile,
) -> @scip_model.Document {
  let _ = create_parser()
  let _ = @span.LineIndex::new(file.content)
  let _ = @scip_symbol.is_local_fast("local 0")
  {
    relative_path: file.relative_path,
    language: profile.scip_language_name,
    occurrences: [],
    symbols: [],
    text: "",
    position_encoding: Utf8,
  }
}
