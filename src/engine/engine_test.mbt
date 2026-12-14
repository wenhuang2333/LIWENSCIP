///|
test "RepoEngine end-to-end load, repomap, subgraph, and chunking" {
  let eng = @engine.RepoEngine::new()
  let src_a = "fn run() -> Int { helper() }\n"
  let src_b = "fn helper() -> Int { 42 }\n"
  let idx : @scip_model.ScipIndex = {
    metadata: @scip_model.Metadata::empty(),
    documents: [
      {
        relative_path: "a.mbt",
        language: "MoonBit",
        occurrences: [
          {
            range: { start_line: 0, start_char: 3, end_line: 0, end_char: 6, },
            symbol: "scip-liwen mooncakes m/p 0.1.0 a/run().",
            symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
            override_documentation: [],
            syntax_kind: 16,
            diagnostics: [],
            enclosing_range: Some({
              start_line: 0,
              start_char: 0,
              end_line: 0,
              end_char: 28,
            }),
          },
          {
            range: { start_line: 0, start_char: 18, end_line: 0, end_char: 24, },
            symbol: "scip-liwen mooncakes m/p 0.1.0 b/helper().",
            symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
            override_documentation: [],
            syntax_kind: 15,
            diagnostics: [],
            enclosing_range: None,
          },
        ],
        symbols: [],
        text: src_a,
        position_encoding: Utf16,
      },
      {
        relative_path: "b.mbt",
        language: "MoonBit",
        occurrences: [
          {
            range: { start_line: 0, start_char: 3, end_line: 0, end_char: 9, },
            symbol: "scip-liwen mooncakes m/p 0.1.0 b/helper().",
            symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
            override_documentation: [],
            syntax_kind: 16,
            diagnostics: [],
            enclosing_range: Some({
              start_line: 0,
              start_char: 0,
              end_line: 0,
              end_char: 25,
            }),
          },
        ],
        symbols: [],
        text: src_b,
        position_encoding: Utf16,
      },
    ],
    external_symbols: [],
  }
  let bytes = @scip_model.encode_index(idx)
  let loaded = eng.load_scip_bytes(bytes)
  assert_eq(loaded.documents, 2)
  assert_eq(eng.stats().active_files, 2)
  let map = eng.build_repomap(focus_files=["a.mbt"])
  assert_true(map.used_tokens > 0)
  let sub = eng.query_subgraph(focus_files=["a.mbt"])
  assert_eq(sub.nodes.length(), 2)
  assert_eq(sub.edges.length(), 1)
  assert_eq(eng.chunk_file("b.mbt").length(), 1)
}
