///|
test "chunker covers all lines and attaches symbol metadata" {
  let src =
    #|fn alpha() -> Int {
    #|  1
    #|}
    #|
    #|fn beta() -> Int {
    #|  alpha()
    #|}
  let doc : @scip_model.Document = {
    relative_path: "src/sample.mbt",
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 3, end_line: 0, end_char: 8, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 s/alpha().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: 0,
          start_char: 0,
          end_line: 2,
          end_char: 1,
        }),
      },
      {
        range: { start_line: 4, start_char: 3, end_line: 4, end_char: 7, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 s/beta().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: 4,
          start_char: 0,
          end_line: 6,
          end_char: 1,
        }),
      },
      {
        range: { start_line: 5, start_char: 2, end_line: 5, end_char: 7, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 s/alpha().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
        override_documentation: [],
        syntax_kind: 15,
        diagnostics: [],
        enclosing_range: None,
      },
    ],
    symbols: [],
    text: src,
    position_encoding: Utf16,
  }
  let chunks = @chunker.chunk_document(src, doc)
  assert_eq(chunks.length(), 1)
  assert_eq(chunks[0].defined_symbols.length(), 2)
  assert_eq(chunks[0].referenced_symbols.length(), 1)
  assert_true(chunks[0].token_count <= 512)
}
