///|
fn build_50k_edge_graph() -> (@graph.SymbolGraph, @graph.FileId) {
  let g = @graph.SymbolGraph::new()
  // 250 files x 8 defs + ~100 refs/file = ~25K ref + ~25K reverse/call/define edges (~50K+ CSR edges)
  let n_files = 250
  let defs_per_file = 8
  let mut first_fid = @graph.FileId(0)
  for f = 0; f < n_files; f = f + 1 {
    let occs : Array[@scip_model.Occurrence] = []
    for d = 0; d < defs_per_file; d = d + 1 {
      let sym = "scip-liwen mooncakes m/p 0.1.0 f" +
        f.to_string() +
        "/s" +
        d.to_string() +
        "()."
      occs.push({
        range: {
          start_line: d * 10,
          start_char: 3,
          end_line: d * 10,
          end_char: 6,
        },
        symbol: sym,
        symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
        override_documentation: [],
        syntax_kind: 16,
        diagnostics: [],
        enclosing_range: Some({
          start_line: d * 10,
          start_char: 0,
          end_line: d * 10 + 8,
          end_char: 1,
        }),
      })
      for r = 1; r <= 12; r = r + 1 {
        let tf = (f + r * 7 + d) % n_files
        let td = (d + r) % defs_per_file
        occs.push({
          range: {
            start_line: d * 10 + 1,
            start_char: r,
            end_line: d * 10 + 1,
            end_char: r + 1,
          },
          symbol: "scip-liwen mooncakes m/p 0.1.0 f" +
          tf.to_string() +
          "/s" +
          td.to_string() +
          "().",
          symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
          override_documentation: [],
          syntax_kind: 15,
          diagnostics: [],
          enclosing_range: None,
        })
      }
    }
    let fid = g.upsert_document({
      relative_path: "src/f" + f.to_string() + ".mbt",
      language: "MoonBit",
      occurrences: occs,
      symbols: [],
      text: "",
      position_encoding: Utf16,
    })
    if f == 0 {
      first_fid = fid
    }
  }
  (g, first_fid)
}

///|
test "bench_ppr_50k_edges_compile_cold_warm" (b : @bench.T) {
  let (g, f0) = build_50k_edge_graph()
  let cfg = @ppr.PprConfig::default()
  let q : @ppr.PprQuery = {
    focus_files: [f0],
    focus_symbols: [],
    focus_is_test: false,
  }
  let csr = @ppr.compile_csr(g, cfg)
  let cold = @ppr.run_ppr(g, csr, q, cfg)

  b.bench(name="compile_csr_50k", fn() { b.keep(@ppr.compile_csr(g, cfg)) })
  b.bench(name="ppr_cold_50k", fn() { b.keep(@ppr.run_ppr(g, csr, q, cfg)) })
  b.bench(name="ppr_warm_50k", fn() {
    b.keep(@ppr.run_ppr(g, csr, q, cfg, warm_opt=Some(cold.next_warm)))
  })
}
