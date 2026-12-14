///|
priv enum GraphOpKind {
  UpsertA1
  UpsertA2
  UpsertB
  RemoveA
  RemoveB
}

///|
fn make_sample_doc(
  path : String,
  def_sym : String,
  ref_sym : String,
  impl_trait : String,
) -> @scip_model.Document {
  {
    relative_path: path,
    language: "MoonBit",
    occurrences: [
      {
        range: { start_line: 0, start_char: 0, end_line: 0, end_char: 5, },
        symbol: def_sym,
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
        range: { start_line: 1, start_char: 2, end_line: 1, end_char: 6, },
        symbol: ref_sym,
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
        override_documentation: [],
        syntax_kind: 15,
        diagnostics: [],
        enclosing_range: None,
      },
    ],
    symbols: [
      {
        symbol: def_sym,
        documentation: [],
        relationships: [
          {
            symbol: impl_trait,
            is_reference: true,
            is_implementation: true,
            is_type_definition: false,
            is_definition: false,
          },
        ],
        kind: @scip_model.KIND_FUNCTION,
        display_name: "fn",
        signature_documentation: None,
        enclosing_symbol: "",
      },
    ],
    text: "",
    position_encoding: Utf16,
  }
}

///|
test "prop_p5_incremental_graph_equivalence" {
  let doc_a1 = make_sample_doc(
    "a.mbt", "scip-liwen mooncakes m/p 0.1.0 a/f1().", "scip-liwen mooncakes m/p 0.1.0 b/g().",
    "scip-liwen mooncakes m/p 0.1.0 tr/T#m().",
  )
  let doc_a2 = make_sample_doc(
    "a.mbt", "scip-liwen mooncakes m/p 0.1.0 a/f2().", "scip-liwen mooncakes m/p 0.1.0 c/h().",
    "scip-liwen mooncakes m/p 0.1.0 tr/T2#m().",
  )
  let doc_b = make_sample_doc(
    "b.mbt", "scip-liwen mooncakes m/p 0.1.0 b/g().", "scip-liwen mooncakes m/p 0.1.0 a/f1().",
    "scip-liwen mooncakes m/p 0.1.0 tr/T#m().",
  )
  @quickcheck.check(count=300U, fn(seq : Array[Int32]) -> Bool {
    let g_inc = @graph.SymbolGraph::new()
    let final_docs : Map[String, @scip_model.Document] = Map([])
    for raw in seq {
      let idx = (raw & 0x7FFF_FFFF) % 5
      let op = match idx {
        0 => UpsertA1
        1 => UpsertA2
        2 => UpsertB
        3 => RemoveA
        _ => RemoveB
      }
      match op {
        UpsertA1 => {
          ignore(g_inc.upsert_document(doc_a1))
          final_docs["a.mbt"] = doc_a1
        }
        UpsertA2 => {
          ignore(g_inc.upsert_document(doc_a2))
          final_docs["a.mbt"] = doc_a2
        }
        UpsertB => {
          ignore(g_inc.upsert_document(doc_b))
          final_docs["b.mbt"] = doc_b
        }
        RemoveA => {
          ignore(g_inc.remove_document("a.mbt"))
          final_docs.remove("a.mbt")
        }
        RemoveB => {
          ignore(g_inc.remove_document("b.mbt"))
          final_docs.remove("b.mbt")
        }
      }
    }
    let g_full = @graph.SymbolGraph::new()
    for _, d in final_docs {
      ignore(g_full.upsert_document(d))
    }
    g_inc.canonical_snapshot() == g_full.canonical_snapshot()
  })
}
