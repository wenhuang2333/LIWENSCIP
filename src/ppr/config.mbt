///|
#derive(Eq, @debug.Debug)
pub(all) struct PprConfig {
  alpha : Double
  tolerance : Double
  max_iters : Int32
  enable_idf : Bool
  beta_own : Double
  beta_contain : Double
  beta_call : Double
  beta_impl : Double
  gamma_rev : Double
  gamma_call_rev : Double
  file_prior_blend : Double
}

///|
pub fn PprConfig::default() -> PprConfig {
  {
    alpha: 0.85,
    tolerance: 1.0e-6,
    max_iters: 60,
    enable_idf: true,
    beta_own: 2.0,
    beta_contain: 0.6,
    beta_call: 1.25,
    beta_impl: 1.5,
    gamma_rev: 0.20,
    gamma_call_rev: 0.25,
    file_prior_blend: 0.25,
  }
}

///|
pub(all) struct PprQuery {
  focus_files : Array[@graph.FileId]
  focus_symbols : Array[@graph.SymId]
  focus_is_test : Bool
}
