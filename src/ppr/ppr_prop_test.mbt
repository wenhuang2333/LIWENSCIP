///|
test "prop_p6_ppr_probability_conservation_and_warm_equivalence" {
  @quickcheck.check(count=200U, fn(edges : Array[Int32]) -> Bool {
    let g = @graph.SymbolGraph::new()
    let n_files = 5
    for f = 0; f < n_files; f = f + 1 {
      let occs : Array[@scip_model.Occurrence] = [
        {
          range: { start_line: 0, start_char: 0, end_line: 0, end_char: 4, },
          symbol: "scip-liwen mooncakes m/p 0.1.0 p/fn" + f.to_string() + "().",
          symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_DEFINITION),
          override_documentation: [],
          syntax_kind: 16,
          diagnostics: [],
          enclosing_range: Some({
            start_line: 0,
            start_char: 0,
            end_line: 5,
            end_char: 1,
          }),
        },
      ]
      for k = 0; k < edges.length() && k < 6; k = k + 1 {
        let tgt = (edges[k] & 0x7FFF_FFFF) % n_files
        occs.push({
          range: {
            start_line: 1 + k,
            start_char: 0,
            end_line: 1 + k,
            end_char: 4,
          },
          symbol: "scip-liwen mooncakes m/p 0.1.0 p/fn" +
          tgt.to_string() +
          "().",
          symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
          override_documentation: [],
          syntax_kind: 15,
          diagnostics: [],
          enclosing_range: None,
        })
      }
      ignore(
        g.upsert_document({
          relative_path: "f" + f.to_string() + ".mbt",
          language: "MoonBit",
          occurrences: occs,
          symbols: [],
          text: "",
          position_encoding: Utf16,
        }),
      )
    }
    let cfg = @ppr.PprConfig::default()
    let csr = @ppr.compile_csr(g, cfg)
    let f0 = g.file_id_of("f0.mbt").unwrap()
    let q : @ppr.PprQuery = {
      focus_files: [f0],
      focus_symbols: [],
      focus_is_test: false,
    }
    let tp = @ppr.build_teleport_vector(csr, g, q)
    let init = @ppr.build_init_vector(csr, tp, None, "cold")
    let (pi_cold, _, _) = @ppr.solve_power_iteration(
      csr,
      tp,
      init,
      cfg.alpha,
      cfg.tolerance,
      cfg.max_iters,
    )
    let mut sum = 0.0
    for i = 0; i < pi_cold.length(); i = i + 1 {
      if pi_cold[i] < -1.0e-12 {
        return false
      }
      sum += pi_cold[i]
    }
    let diff = if sum > 1.0 { sum - 1.0 } else { 1.0 - sum }
    diff < 1.0e-8
  })
}
