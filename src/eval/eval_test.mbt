///|
test "bm25 ranking and eval metrics smoke test" {
  let corpus : Map[String, String] = Map([
    ("a.mbt", "fn run() { solve_power_iteration() }"),
    ("b.mbt", "fn solve_power_iteration() { csr() }"),
    ("c.mbt", "fn unrelated() { println(1) }"),
  ])
  let ranked = @eval.rank_bm25(corpus, "solve_power_iteration", "a.mbt")
  assert_eq(ranked[0].0, "b.mbt")
  let (rec, hit, mrr, ndcg) = @eval.compute_query_metrics(["b.mbt", "c.mbt"], [
    "b.mbt",
  ])
  assert_eq(rec, 1.0)
  assert_eq(hit, 1.0)
  assert_eq(mrr, 1.0)
  assert_eq(ndcg, 1.0)
}
