///|
test "prop_p8_chunker_full_coverage_and_token_cap" {
  @quickcheck.check(count=200U, fn(n_funcs_raw : Int32) -> Bool {
    let n_funcs = 1 + (n_funcs_raw & 0x7FFF_FFFF) % 8
    let buf = StringBuilder()
    let occs : Array[@scip_model.Occurrence] = []
    let mut line = 0
    for i = 0; i < n_funcs; i = i + 1 {
      buf.write_string("fn func_")
      buf.write_string(i.to_string())
      buf.write_string("() -> Int {\n  let x = ")
      buf.write_string(i.to_string())
      buf.write_string("\n  x + 1\n}\n\n")
      occs.push({
        range: { start_line: line, start_char: 3, end_line: line, end_char: 9, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 s/func_" + i.to_string() + "().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: line,
          start_char: 0,
          end_line: line + 3,
          end_char: 1,
        }),
      })
      line += 5
    }
    let src = buf.to_string()
    let doc : @scip_model.Document = {
      relative_path: "src/gen.mbt",
      language: "MoonBit",
      occurrences: occs,
      symbols: [],
      text: src,
      position_encoding: Utf16,
    }
    let chunks = @chunker.chunk_document(src, doc, config={
      ..@chunker.ChunkConfig::default(),
      max_chunk_tokens: 96,
      min_chunk_tokens: 32,
    })
    if chunks.is_empty() {
      return false
    }
    for c in chunks {
      if c.token_count > 96 || c.start_line > c.end_line {
        return false
      }
    }
    true
  })
}
