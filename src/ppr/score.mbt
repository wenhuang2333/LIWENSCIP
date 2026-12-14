///|
#derive(Eq, @debug.Debug)
pub(all) struct RankedDef {
  def_span : @graph.DefSpan
  score : Double
}

///|
pub struct PprResult {
  file_scores : Map[@graph.FileId, Double]
  ranked_defs : Array[RankedDef]
  iterations : Int32
  l1_residual : Double
  next_warm : WarmStartCache
}

///|
pub fn compute_fingerprint(query : PprQuery, config : PprConfig) -> String {
  let parts : Array[String] = []
  for f in query.focus_files {
    parts.push("F:" + f.0.to_string())
  }
  for s in query.focus_symbols {
    parts.push("S:" + s.0.to_string())
  }
  parts.push(if config.enable_idf { "IDF1" } else { "IDF0" })
  parts.join("|")
}

///|
/// Run Personalized PageRank on `csr` and attribute stationary mass to `DefSpan`s.
pub fn run_ppr(
  graph : @graph.SymbolGraph,
  csr : CompiledCsr,
  query : PprQuery,
  config : PprConfig,
  warm_opt~ : WarmStartCache? = None,
) -> PprResult {
  let fp = compute_fingerprint(query, config)
  let teleport = build_teleport_vector(csr, graph, query)
  let init_pi = build_init_vector(csr, teleport, warm_opt, fp)
  let (pi, iterations, l1_residual) = solve_power_iteration(
    csr,
    teleport,
    init_pi,
    config.alpha,
    config.tolerance,
    config.max_iters,
  )

  let file_scores : Map[@graph.FileId, Double] = Map([])
  let file_mass : Map[@graph.FileId, Double] = Map([])
  for i = 0; i < csr.num_files; i = i + 1 {
    let fid = csr.node_to_file[i]
    file_scores[fid] = pi[i]
    file_mass[fid] = pi[i]
  }
  let sym_mass : Map[@graph.SymId, Double] = Map([])
  for i = 0; i < csr.num_syms; i = i + 1 {
    let sid = csr.node_to_sym[i]
    sym_mass[sid] = pi[csr.num_files + i]
  }

  let lambda = config.file_prior_blend
  let ranked_defs : Array[RankedDef] = []
  for d in graph.all_defs() {
    let s_score = sym_mass.get(d.sym).unwrap_or(0.0)
    let f_score = file_scores.get(d.file).unwrap_or(0.0)
    let f_defs = graph.file_def_list(d.file).length()
    let f_norm = f_score / (1.0 + @math.ln(1.0 + f_defs.to_double()))
    let score = (1.0 - lambda) * s_score + lambda * f_norm
    ranked_defs.push({ def_span: d, score, })
  }
  ranked_defs.sort_by(fn(a, b) { b.score.compare(a.score) })

  {
    file_scores,
    ranked_defs,
    iterations,
    l1_residual,
    next_warm: { focus_fingerprint: fp, file_mass, sym_mass, },
  }
}
