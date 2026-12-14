///|
pub struct WeightConfig {
  alpha : Double
  idf_boost : Double
}

///|
pub fn WeightConfig::default() -> WeightConfig {
  { alpha: 0.85, idf_boost: 1.5, }
}

///|
pub fn weighted_score(cfg : WeightConfig, tf : Double, df : Int32) -> Double {
  let idf = cfg.idf_boost / (1.0 + df.to_double())
  cfg.alpha * tf * idf
}
