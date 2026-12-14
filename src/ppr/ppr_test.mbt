///|
test "ppr probability conservation and warm-start acceleration" {
  let g = @graph.SymbolGraph::new()
  let doc_a : @scip_model.Document = {
    relative_path: "a.mbt",
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 0, end_line: 0, end_char: 4, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 a/fa().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: 0,
          start_char: 0,
          end_line: 3,
          end_char: 1,
        }),
      },
      {
        range: { start_line: 1, start_char: 2, end_line: 1, end_char: 4, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 b/fb().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
        override_documentation: [],
        syntax_kind: 15,
        diagnostics: [],
        enclosing_range: None,
      },
    ],
    symbols: [],
    text: "",
    position_encoding: Utf16,
  }
  let doc_b : @scip_model.Document = {
    relative_path: "b.mbt",
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 0, end_line: 0, end_char: 4, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 b/fb().",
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
    ],
    symbols: [],
    text: "",
    position_encoding: Utf16,
  }
  let fa = g.upsert_document(doc_a)
  ignore(g.upsert_document(doc_b))
  let cfg = @ppr.PprConfig::default()
  let csr = @ppr.compile_csr(g, cfg)
  let q : @ppr.PprQuery = {
    focus_files: [fa],
    focus_symbols: [],
    focus_is_test: false,
  }
  let res1 = @ppr.run_ppr(g, csr, q, cfg)
  assert_true(res1.l1_residual < cfg.tolerance)
  let res2 = @ppr.run_ppr(g, csr, q, cfg, warm_opt=Some(res1.next_warm))
  assert_true(res2.iterations <= 2)
}
