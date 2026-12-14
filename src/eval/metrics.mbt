///|
#derive(Eq, @debug.Debug)
pub(all) struct EvalSample {
  commit_sha : String
  seed_file : String
  target_files : Array[String]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct EvalRow {
  budget : Int32
  method_name : String
  recall : Double
  hit_rate : Double
  mrr : Double
  ndcg : Double
  avg_utilization : Double
}

///|
pub fn compute_query_metrics(
  predicted_files : Array[String],
  targets : Array[String],
) -> (Double, Double, Double, Double) {
  if targets.is_empty() {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let target_set : @set.Set[String] = @set.Set([])
  for t in targets {
    target_set.insert(t)
  }
  let mut hits = 0
  let mut first_rank = 0
  let mut dcg = 0.0
  for i = 0; i < predicted_files.length(); i = i + 1 {
    if target_set.contains(predicted_files[i]) {
      hits += 1
      if first_rank == 0 {
        first_rank = i + 1
      }
      dcg += 1.0 / @math.log2((i + 2).to_double())
    }
  }
  let recall = hits.to_double() / targets.length().to_double()
  let hit = if hits > 0 { 1.0 } else { 0.0 }
  let mrr = if first_rank > 0 { 1.0 / first_rank.to_double() } else { 0.0 }
  let mut idcg = 0.0
  let ideal_k = if predicted_files.length() < targets.length() {
    predicted_files.length()
  } else {
    targets.length()
  }
  for i = 0; i < ideal_k; i = i + 1 {
    idcg += 1.0 / @math.log2((i + 2).to_double())
  }
  let ndcg = if idcg > 0.0 { dcg / idcg } else { 0.0 }
  (recall, hit, mrr, ndcg)
}
