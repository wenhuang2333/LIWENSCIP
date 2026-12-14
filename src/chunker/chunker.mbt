///|
fn collect_line_range_symbols(
  doc : @scip_model.Document,
  start_line : Int32,
  end_line : Int32,
) -> (Array[String], Array[String]) {
  let defs : Array[String] = []
  let refs : Array[String] = []
  let seen_def : Map[String, Bool] = Map([])
  let seen_ref : Map[String, Bool] = Map([])
  for occ in doc.occurrences {
    if occ.symbol.is_empty() || @scip_symbol.is_local_fast(occ.symbol) {
      continue
    }
    let l = occ.range.start_line
    if l >= start_line && l <= end_line {
      if occ.symbol_roles.is_definition() {
        if !seen_def.contains(occ.symbol) {
          seen_def[occ.symbol] = true
          defs.push(occ.symbol)
        }
      } else if !seen_ref.contains(occ.symbol) {
        seen_ref[occ.symbol] = true
        refs.push(occ.symbol)
      }
    }
  }
  (defs, refs)
}

///|
fn join_lines(
  li : @span.LineIndex,
  start_line : Int32,
  end_line : Int32,
) -> String {
  let buf = StringBuilder()
  for l = start_line; l <= end_line; l = l + 1 {
    if l > start_line {
      buf.write_char('\n')
    }
    buf.write_string(li.line_text(l))
  }
  buf.to_string()
}

///|
/// Split a source file into AST/SCIP-boundary-aligned `CodeChunk`s.
pub fn chunk_document(
  source : String,
  doc : @scip_model.Document,
  config~ : ChunkConfig = ChunkConfig::default(),
) -> Array[CodeChunk] {
  let li = @span.LineIndex::new(source)
  let total_lines = li.line_count()
  if total_lines == 0 || source.is_empty() {
    return []
  }

  // Extract top-level definition ranges as preferred split boundaries
  let boundaries : Array[(Int32, Int32, String)] = []
  for occ in doc.occurrences {
    if occ.symbol_roles.is_definition() &&
      !occ.symbol.is_empty() &&
      !@scip_symbol.is_local_fast(occ.symbol) {
      let er = occ.enclosing_range.unwrap_or(occ.range)
      let sl = if er.start_line < 0 { 0 } else { er.start_line }
      let el = if er.end_line >= total_lines {
        total_lines - 1
      } else {
        er.end_line
      }
      boundaries.push((sl, el, occ.symbol))
    }
  }
  boundaries.sort_by(fn(a, b) {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      b.1.compare(a.1)
    }
  })

  // Keep only non-overlapping top-level intervals
  let top_spans : Array[(Int32, Int32, String)] = []
  let mut cursor = 0
  for b in boundaries {
    let (sl, el, sym) = b
    if sl >= cursor {
      if sl > cursor {
        top_spans.push((cursor, sl - 1, ""))
      }
      top_spans.push((sl, el, sym))
      cursor = el + 1
    }
  }
  if cursor < total_lines {
    top_spans.push((cursor, total_lines - 1, ""))
  }
  if top_spans.is_empty() {
    top_spans.push((0, total_lines - 1, ""))
  }

  // Pack sibling spans and split oversized spans
  let chunks : Array[CodeChunk] = []
  let mut cur_start = top_spans[0].0
  let mut cur_end = top_spans[0].1
  let mut cur_scopes : Array[String] = []
  if !top_spans[0].2.is_empty() {
    cur_scopes.push(top_spans[0].2)
  }

  let emit_range = fn(sl : Int32, el : Int32, scopes : Array[String]) {
    let mut s = sl
    while s <= el {
      let mut e = s
      while e < el {
        let candidate = join_lines(li, s, e + 1)
        let hdr = if config.inject_context_header {
          "// File: " + doc.relative_path + "\n"
        } else {
          ""
        }
        if @token_port.count_tokens(hdr + candidate) > config.max_chunk_tokens {
          break
        }
        e += 1
      }
      let hdr = if config.inject_context_header {
        "// File: " + doc.relative_path + "\n"
      } else {
        ""
      }
      let body = join_lines(li, s, e)
      let full_content = hdr + body
      let (defs, refs) = collect_line_range_symbols(doc, s, e)
      let idx = chunks.length()
      chunks.push({
        chunk_id: doc.relative_path + "#" + idx.to_string(),
        file_path: doc.relative_path,
        language: doc.language,
        start_line: s,
        end_line: e,
        enclosing_symbols: scopes.copy(),
        defined_symbols: defs,
        referenced_symbols: refs,
        context_header: hdr,
        content: full_content,
        token_count: @token_port.count_tokens(full_content),
      })
      if e >= el {
        break
      }
      let next_s = e + 1 - config.overlap_lines
      s = if next_s > s { next_s } else { e + 1 }
    }
  }

  for i = 1; i < top_spans.length(); i = i + 1 {
    let (sl, el, sym) = top_spans[i]
    let merged_body = join_lines(li, cur_start, el)
    let cur_body = join_lines(li, cur_start, cur_end)
    let can_merge = @token_port.count_tokens(merged_body) <=
      config.max_chunk_tokens &&
      @token_port.count_tokens(cur_body) < config.min_chunk_tokens
    if can_merge {
      cur_end = el
      if !sym.is_empty() {
        cur_scopes.push(sym)
      }
    } else {
      emit_range(cur_start, cur_end, cur_scopes)
      cur_start = sl
      cur_end = el
      cur_scopes = if sym.is_empty() { [] } else { [sym] }
    }
  }
  emit_range(cur_start, cur_end, cur_scopes)
  chunks
}
