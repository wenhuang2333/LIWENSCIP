///|
test "token_port default estimator monotonicity and non-zero" {
  assert_eq(@token_port.count_tokens(""), 0)
  let short = @token_port.count_tokens("pub fn foo() -> Int")
  let long = @token_port.count_tokens(
    "pub fn SymbolGraph::upsert_document(self : SymbolGraph, doc : Document) -> FileId",
  )
  assert_true(short > 0)
  assert_true(long > short)
  assert_eq(@token_port.tokenizer_name(), "heuristic:code-aware-v1")
}
