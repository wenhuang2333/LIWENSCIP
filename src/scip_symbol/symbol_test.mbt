///|
test "parse and format local and all 8 global descriptor suffixes" {
  assert_true(@scip_symbol.is_local_fast("local 42"))
  assert_eq(@scip_symbol.parse_symbol("local 42"), Local("42"))

  let samples = [
    "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/graph/SymbolGraph#upsert_document(+1).(doc)",
    "scip-typescript npm my-pkg 1.0.0 ns/`foo bar`#`back``tick`!meta:[T]", "rust-analyzer cargo . . core/fmt/Display#",
  ]
  for raw in samples {
    let parsed = @scip_symbol.parse_symbol(raw)
    assert_eq(@scip_symbol.format_symbol(parsed), raw)
  }

  let s = @scip_symbol.parse_symbol(samples[0])
  assert_eq(@scip_symbol.short_name(s), "upsert_document")
  match s {
    Global(g) => {
      let parent = @scip_symbol.parent_symbol(g).unwrap()
      assert_eq(
        @scip_symbol.format_symbol(Global(parent)),
        "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/graph/SymbolGraph#upsert_document(+1).",
      )
    }
    Local(_) => assert_true(false)
  }
}

///|
test "space escaping in header fields and error cases" {
  let sym : @scip_symbol.ScipSymbol = Global({
    scheme: "custom scheme",
    pkg: { manager: "mgr", name: "my pkg", version: "1.0", },
    descriptors: [{ name: "Foo", disambiguator: "", suffix: Type, }],
  })
  let formatted = @scip_symbol.format_symbol(sym)
  assert_eq(formatted, "custom  scheme mgr my  pkg 1.0 Foo#")
  assert_eq(@scip_symbol.parse_symbol(formatted), sym)

  let bad1 : Result[@scip_symbol.ScipSymbol, @scip_symbol.SymbolParseError] = Ok(
    @scip_symbol.parse_symbol(""),
  ) catch {
    e => Err(e)
  }
  assert_true(bad1 is Err(@scip_symbol.EmptySymbol))
  let bad2 : Result[@scip_symbol.ScipSymbol, @scip_symbol.SymbolParseError] = Ok(
    @scip_symbol.parse_symbol("local bad space"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad2 is Err(@scip_symbol.InvalidLocalId(..)))
}
