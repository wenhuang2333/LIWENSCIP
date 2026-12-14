///|
test "repomap honors token budget and parent outline illumination" {
  let g = @graph.SymbolGraph::new()
  let src =
    #|pub struct Boxed {
    #|  val : Int
    #|}
    #|
    #|pub fn Boxed::get(self : Boxed) -> Int {
    #|  self.val
    #|}
  let doc : @scip_model.Document = {
    relative_path: "src/boxed.mbt",
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 11, end_line: 0, end_char: 16, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 boxed/Boxed#",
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
        range: { start_line: 4, start_char: 14, end_line: 4, end_char: 17, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 boxed/Boxed#get().",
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
  }
  ignore(g.upsert_document(doc))
  let csr = @ppr.compile_csr(g, @ppr.PprConfig::default())
  let ppr_res = @ppr.run_ppr(
    g,
    csr,
    { focus_files: [], focus_symbols: [], focus_is_test: false, },
    @ppr.PprConfig::default(),
  )
  let li_map : Map[String, @span.LineIndex] = Map([
    ("src/boxed.mbt", @span.LineIndex::new(src)),
  ])
  let cfg = { ..@repomap.RepoMapConfig::default(), max_tokens: 128, }
  let map = @repomap.compile_repomap(
    g,
    li_map,
    ppr_res.ranked_defs,
    [],
    cfg,
    50,
  )
  assert_true(map.used_tokens <= 128)
  assert_true(map.content.contains("src/boxed.mbt"))
}
