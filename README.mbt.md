# liwenscip

Executable package examples verified by `moon test`.

```mbt check
///|
test "scip_symbol roundtrip" {
  let raw = "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/graph/SymbolGraph#"
  let sym = @liwenscip.parse_symbol(raw)
  assert_eq(@liwenscip.format_symbol(sym), raw)
}
```
