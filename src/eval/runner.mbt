///|
/// Run LOFO evaluation across budgets on `RepoEngine` for all 4 baselines:
/// `flat`, `bm25` (with identical RepoMap outline renderer), `raw_ppr`, and `liwenscip_ppr`.
pub fn run_ppr_eval(
  eng : @engine.RepoEngine,
  samples : Array[EvalSample],
  budgets : Array[Int32],
  baselines~ : Array[String] = ["flat", "bm25", "raw_ppr", "liwenscip_ppr"],
) -> Array[EvalRow] {
  let rows : Array[EvalRow] = []
  if samples.is_empty() {
    return rows
  }
  let all_paths = eng.file_paths()
  let all_defs = eng.graph.all_defs()
  let defs_by_path : Map[String, Array[@ppr.RankedDef]] = Map([])
  for d in all_defs {
    let p = eng.graph.file_path(d.file)
    match defs_by_path.get(p) {
      Some(arr) => arr.push({ def_span: d, score: 1.0, })
      None => defs_by_path[p] = [{ def_span: d, score: 1.0, }]
    }
  }

  for budget in budgets {
    for method_name in baselines {
      let mut sum_rec = 0.0
      let mut sum_hit = 0.0
      let mut sum_mrr = 0.0
      let mut sum_ndcg = 0.0
      let mut sum_util = 0.0

      for s in samples {
        let res : @repomap.RepoMapResult = match method_name {
          "flat" => {
            let ranked : Array[@ppr.RankedDef] = []
            for p in all_paths {
              if p == s.seed_file {
                continue
              }
              for rd in defs_by_path.get(p).unwrap_or([]) {
                ranked.push(rd)
              }
            }
            @repomap.compile_repomap(
              eng.graph,
              eng.line_indexes,
              ranked,
              [],
              { ..@repomap.RepoMapConfig::default(), max_tokens: budget, },
              eng.stats().total_source_tokens,
            )
          }
          "bm25" => {
            let qtext = eng.sources.get(s.seed_file).unwrap_or(s.seed_file)
            let bm25_files = rank_bm25(eng.sources, qtext, s.seed_file)
            let ranked : Array[@ppr.RankedDef] = []
            for pair in bm25_files {
              let (p, sc) = pair
              for rd in defs_by_path.get(p).unwrap_or([]) {
                ranked.push({ def_span: rd.def_span, score: sc, })
              }
            }
            @repomap.compile_repomap(
              eng.graph,
              eng.line_indexes,
              ranked,
              [],
              { ..@repomap.RepoMapConfig::default(), max_tokens: budget, },
              eng.stats().total_source_tokens,
            )
          }
          "raw_ppr" =>
            eng.build_repomap(
              focus_files=[s.seed_file],
              ppr_config={ ..@ppr.PprConfig::default(), enable_idf: false, },
              map_config={
                ..@repomap.RepoMapConfig::default(),
                max_tokens: budget,
                exclude_focus_files: true,
              },
            )
          _ =>
            eng.build_repomap(
              focus_files=[s.seed_file],
              ppr_config=@ppr.PprConfig::default(),
              map_config={
                ..@repomap.RepoMapConfig::default(),
                max_tokens: budget,
                exclude_focus_files: true,
              },
            )
        }
        let (rec, hit, mrr, ndcg) = compute_query_metrics(
          res.selected_files,
          s.target_files,
        )
        sum_rec += rec
        sum_hit += hit
        sum_mrr += mrr
        sum_ndcg += ndcg
        sum_util += if budget > 0 {
          res.used_tokens.to_double() / budget.to_double()
        } else {
          0.0
        }
      }
      let n = samples.length().to_double()
      rows.push({
        budget,
        method_name,
        recall: sum_rec / n,
        hit_rate: sum_hit / n,
        mrr: sum_mrr / n,
        ndcg: sum_ndcg / n,
        avg_utilization: sum_util / n,
      })
    }
  }
  rows
}
