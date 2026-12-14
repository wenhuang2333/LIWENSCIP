///|
test "interval stack call derivation and trait impl queries" {
  let g = @graph.SymbolGraph::new()
  let doc : @scip_model.Document = {
    relative_path: "src/app.mbt",
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 7, end_line: 0, end_char: 13, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 app/caller().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: 0,
          start_char: 0,
          end_line: 4,
          end_char: 1,
        }),
      },
      {
        range: { start_line: 1, start_char: 2, end_line: 1, end_char: 8, },
        symbol: "scip-liwen mooncakes m/p 0.1.0 app/callee().",
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
        override_documentation: [],
        syntax_kind: 15,
        diagnostics: [],
        enclosing_range: None,
      },
    ],
    symbols: [
      {
        symbol: "scip-liwen mooncakes m/p 0.1.0 app/caller().",
        documentation: [],
        relationships: [
          {
            symbol: "scip-liwen mooncakes m/p 0.1.0 app/Runner#run().",
            is_reference: true,
            is_implementation: true,
            is_type_definition: false,
            is_definition: false,
          },
        ],
        kind: @scip_model.KIND_FUNCTION,
        display_name: "caller",
        signature_documentation: None,
        enclosing_symbol: "",
      },
    ],
    text: "",
    position_encoding: Utf16,
  }
  ignore(g.upsert_document(doc))
  let caller_id = g
    .sym_id_of("scip-liwen mooncakes m/p 0.1.0 app/caller().")
    .unwrap()
  let tree = g.call_hierarchy(caller_id, Outgoing)
  assert_eq(tree.children.length(), 1)
  assert_eq(
    tree.children[0].symbol_name,
    "scip-liwen mooncakes m/p 0.1.0 app/callee().",
  )
  let tr_id = g
    .sym_id_of("scip-liwen mooncakes m/p 0.1.0 app/Runner#run().")
    .unwrap()
  assert_eq(g.find_implementations(tr_id).length(), 1)
}
