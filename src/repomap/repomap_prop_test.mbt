///|
test "prop_p7_repomap_hard_token_budget_invariant" {
  let g = @graph.SymbolGraph::new()
  let li_map : Map[String, @span.LineIndex] = Map([])
  for f = 0; f < 6; f = f + 1 {
    let path = "src/mod" + f.to_string() + ".mbt"
    let src = "pub struct S" +
      f.to_string() +
      " {\n  val : Int\n}\n\npub fn S" +
      f.to_string() +
      "::run(self : S" +
      f.to_string() +
      ") -> Int {\n  self.val\n}\n"
    li_map[path] = @span.LineIndex::new(src)
    ignore(
      g.upsert_document({
        relative_path: path,
        language: "MoonBit",
        occurrences: [
          {
            range: { start_line: 0, start_char: 11, end_line: 0, end_char: 13, },
            symbol: "scip-liwen mooncakes m/p 0.1.0 mod/S" + f.to_string() + "#",
            symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
            override_documentation: [],
            syntax_kind: 19,
            diagnostics: [],
            enclosing_range: Some({
              start_line: 0,
              start_char: 0,
              end_line: 2,
              end_char: 1,
            }),
          },
          {
            range: { start_line: 4, start_char: 10, end_line: 4, end_char: 13, },
            symbol: "scip-liwen mooncakes m/p 0.1.0 mod/S" +
            f.to_string() +
            "#run().",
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
        ],
        symbols: [],
        text: src,
        position_encoding: Utf16,
      }),
    )
  }
  let csr = @ppr.compile_csr(g, @ppr.PprConfig::default())
  let ppr_res = @ppr.run_ppr(
    g,
    csr,
    { focus_files: [], focus_symbols: [], focus_is_test: false, },
    @ppr.PprConfig::default(),
  )
  @quickcheck.check(count=200U, fn(raw_b : Int32) -> Bool {
    let budget = 20 + (raw_b & 0x7FFF_FFFF) % 2000
    let cfg = { ..@repomap.RepoMapConfig::default(), max_tokens: budget, }
    let res = @repomap.compile_repomap(
      g,
      li_map,
      ppr_res.ranked_defs,
      [],
      cfg,
      200,
    )
    res.used_tokens <= budget && @token_port.count_tokens(res.content) <= budget
  })
}
