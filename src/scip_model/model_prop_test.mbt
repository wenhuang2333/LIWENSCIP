///|
test "prop_p4_scip_model_codec_streaming_and_dom" {
  @quickcheck.check(count=300U, fn(nums : Array[Int32]) -> Bool {
    let docs : Array[@scip_model.Document] = []
    let limit = if nums.length() < 5 { nums.length() } else { 5 }
    for i = 0; i < limit; i = i + 1 {
      let v = nums[i] & 0x7FFF_FFFF
      let sl = v % 50
      let el = sl + v % 4
      let sc = v / 7 % 20
      let ec = sc + 1 + v % 10
      docs.push({
        relative_path: "src/f" + i.to_string() + ".mbt",
        language: "MoonBit",
        occurrences: [
          {
            range: {
              start_line: sl,
              start_char: sc,
              end_line: el,
              end_char: ec,
            },
            symbol: "scip-liwen mooncakes m/p 0.1.0 f/sym" +
            i.to_string() +
            "().",
            symbol_roles: @scip_model.SymbolRoles(
              if v % 2 == 0 {
                @scip_model.ROLE_DEFINITION
              } else {
                @scip_model.ROLE_READ_ACCESS
              },
            ),
            override_documentation: [],
            syntax_kind: 16,
            diagnostics: [],
            enclosing_range: Some({
              start_line: sl,
              start_char: 0,
              end_line: el + 2,
              end_char: 1,
            }),
          },
        ],
        symbols: [],
        text: "",
        position_encoding: Utf16,
      })
    }
    let idx : @scip_model.ScipIndex = {
      metadata: {
        version: 0,
        tool_info: { name: "scip-liwen", version: "0.1.0", arguments: [], },
        project_root: "file:///prop",
        text_document_encoding: 1,
      },
      documents: docs,
      external_symbols: [],
    }
    for mode in [@scip_model.Dual, Typed, LegacyPacked] {
      let encoded = @scip_model.encode_index(idx, options={
        range_format: mode,
      })
      let dom = @scip_model.decode_index(encoded) catch { _ => return false }
      if dom != idx {
        return false
      }
      let stream_docs : Array[@scip_model.Document] = []
      @scip_model.decode_index_streaming(encoded, {
        on_metadata: fn(_) { () },
        on_document: fn(d) { stream_docs.push(d) },
        on_external_symbol: fn(_) { () },
      }) catch {
        _ => return false
      }
      if stream_docs != dom.documents {
        return false
      }
    }
    true
  })
}
