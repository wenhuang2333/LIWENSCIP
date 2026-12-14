///|
pub fn compute_rank(tf : Double, df : Int32) -> Double {
  let cfg = WeightConfig::default()
  weighted_score(cfg, tf, df)
}

///|
fn main {
  let score = compute_rank(3.0, 2)
  println("rank=" + score.to_string())
}
