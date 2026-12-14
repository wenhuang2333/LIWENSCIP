///|
test "prop_p3_scip_symbol_roundtrip" {
  let suffixes : Array[@scip_symbol.DescriptorSuffix] = [
    Namespace,
    Type,
    Term,
    Method,
    TypeParameter,
    Parameter,
    Meta,
    Macro,
  ]
  @quickcheck.check(count=500U, fn(seed : Array[Int32]) -> Bool {
    if seed.is_empty() {
      return true
    }
    let pick_name = fn(k : Int32) -> String {
      let m = (k & 0x7FFF_FFFF) % 5
      match m {
        0 => "foo"
        1 => "Bar_1"
        2 => "my space"
        3 => "op`tick"
        _ => "x+y"
      }
    }
    let descs : Array[@scip_symbol.Descriptor] = []
    for i = 0; i < seed.length() && i < 6; i = i + 1 {
      let sfx = suffixes[(seed[i] & 0x7FFF_FFFF) % 8]
      let dis = if sfx == Method && i % 2 == 0 { "+1" } else { "" }
      descs.push({ name: pick_name(seed[i]), disambiguator: dis, suffix: sfx, })
    }
    let sym : @scip_symbol.ScipSymbol = Global({
      scheme: if seed[0] % 2 == 0 {
        "scip-liwen"
      } else {
        "custom scheme"
      },
      pkg: {
        manager: if seed[0] % 3 == 0 {
          ""
        } else {
          "mooncakes"
        },
        name: if seed[0] % 5 == 0 {
          "my pkg"
        } else {
          "mini/app"
        },
        version: "0.1.0",
      },
      descriptors: descs,
    })
    let formatted = @scip_symbol.format_symbol(sym)
    let reparsed = @scip_symbol.parse_symbol(formatted) catch {
      _ => return false
    }
    reparsed == sym && @scip_symbol.format_symbol(reparsed) == formatted
  })
}
