///|
test "scip_model roundtrip across Dual, Typed, and LegacyPacked modes" {
  let occ_single : @scip_model.Occurrence = {
    range: { start_line: 4, start_char: 2, end_line: 4, end_char: 10, },
    symbol: "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/Foo#bar().",
    symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
    override_documentation: ["override doc"],
    syntax_kind: 16,
    diagnostics: [
      {
        severity: 2,
        code: "W001",
        message: "unused",
        source: "scip-liwen",
        tags: [1],
      },
    ],
    enclosing_range: Some({
      start_line: 3,
      start_char: 0,
      end_line: 8,
      end_char: 1,
    }),
  }
  let doc : @scip_model.Document = {
    relative_path: "src/foo.mbt",
    language: "MoonBit",
    occurrences: [occ_single],
    symbols: [
      {
        symbol: occ_single.symbol,
        documentation: ["doc line"],
        relationships: [
          {
            symbol: "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/Tr#bar().",
            is_reference: true,
            is_implementation: true,
            is_type_definition: false,
            is_definition: false,
          },
        ],
        kind: @scip_model.KIND_METHOD,
        display_name: "bar",
        signature_documentation: Some({
          language: "MoonBit",
          text: "pub fn Foo::bar(Self) -> Int",
          occurrences: [],
        }),
        enclosing_symbol: "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/Foo#",
      },
    ],
    text: "",
    position_encoding: Utf16,
  }
  let idx : @scip_model.ScipIndex = {
    metadata: {
      version: 0,
      tool_info: {
        name: "scip-liwen",
        version: "0.1.0",
        arguments: ["--root", "."],
      },
      project_root: "file:///repo",
      text_document_encoding: 1,
    },
    documents: [doc],
    external_symbols: [],
  }

  for mode in [@scip_model.Dual, Typed, LegacyPacked] {
    let encoded = @scip_model.encode_index(idx, options={ range_format: mode, })
    let decoded = @scip_model.decode_index(encoded)
    assert_eq(decoded, idx)
  }
}
