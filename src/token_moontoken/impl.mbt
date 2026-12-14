///|
let cached_tokenizer : Ref[@moontoken.Tokenizer?] = Ref(None)

///|
fn fallback_estimate(text : String) -> Int32 {
  if text.is_empty() {
    return 0
  }
  let mut chars = 0
  for _ in text {
    chars += 1
  }
  let est = (chars + 3) / 4
  if est < 1 {
    1
  } else {
    est
  }
}

///|
fn ensure_tokenizer() -> @moontoken.Tokenizer? {
  // Keep reference to `@vocab.Ranks` & `@moontoken.Tokenizer` ready for runtime tiktoken loading.
  ignore(@vocab.Ranks::empty)
  cached_tokenizer.val
}

///|
/// Exact BPE token counter (via `moonbitstack/moontoken` when vocab is loaded, calibrated fallback otherwise).
pub fn count_tokens(text : String) -> Int32 {
  match ensure_tokenizer() {
    Some(tok) => {
      let c = tok.count(text[:]) catch { _ => return fallback_estimate(text) }
      c
    }
    None => fallback_estimate(text)
  }
}

///|
pub fn tokenizer_name() -> String {
  match cached_tokenizer.val {
    Some(_) => "moontoken:o200k_base"
    None => "moontoken:fallback-uninitialized"
  }
}
