///|
fn is_ascii_alnum_or_underscore(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn is_upper_ascii(ch : Char) -> Bool {
  ch >= 'A' && ch <= 'Z'
}

///|
fn is_lower_ascii(ch : Char) -> Bool {
  ch >= 'a' && ch <= 'z'
}

///|
/// Code-aware zero-dependency token count estimator (conservative vs o200k_base).
pub fn count_tokens(text : String) -> Int32 {
  if text.is_empty() {
    return 0
  }
  let mut score_x100 = 0
  let mut word_len = 0
  let mut space_run = 0
  let mut punct_run = 0
  let mut prev_lower = false

  for ch in text {
    if ch == ' ' || ch == '\t' {
      if word_len > 0 {
        score_x100 += (word_len * 100 + 419) / 420 * 100
        word_len = 0
      }
      if punct_run > 0 {
        score_x100 += (punct_run + 1) / 2 * 100
        punct_run = 0
      }
      space_run += 1
      prev_lower = false
    } else if ch == '\n' || ch == '\r' {
      if word_len > 0 {
        score_x100 += (word_len * 100 + 419) / 420 * 100
        word_len = 0
      }
      if punct_run > 0 {
        score_x100 += (punct_run + 1) / 2 * 100
        punct_run = 0
      }
      if space_run > 0 {
        score_x100 += (space_run + 3) / 4 * 100
        space_run = 0
      }
      if ch == '\n' {
        score_x100 += 50
      }
      prev_lower = false
    } else if ch.to_int() >= 0x80 {
      if word_len > 0 {
        score_x100 += (word_len * 100 + 419) / 420 * 100
        word_len = 0
      }
      if space_run > 0 {
        score_x100 += (space_run + 3) / 4 * 100
        space_run = 0
      }
      if punct_run > 0 {
        score_x100 += (punct_run + 1) / 2 * 100
        punct_run = 0
      }
      score_x100 += 135
      prev_lower = false
    } else if is_ascii_alnum_or_underscore(ch) {
      if space_run > 0 {
        score_x100 += (space_run + 3) / 4 * 100
        space_run = 0
      }
      if punct_run > 0 {
        score_x100 += (punct_run + 1) / 2 * 100
        punct_run = 0
      }
      if prev_lower && is_upper_ascii(ch) && word_len > 0 {
        score_x100 += (word_len * 100 + 419) / 420 * 100
        word_len = 1
      } else {
        word_len += 1
      }
      prev_lower = is_lower_ascii(ch)
    } else {
      if word_len > 0 {
        score_x100 += (word_len * 100 + 419) / 420 * 100
        word_len = 0
      }
      if space_run > 0 {
        score_x100 += (space_run + 3) / 4 * 100
        space_run = 0
      }
      punct_run += 1
      prev_lower = false
    }
  }
  if word_len > 0 {
    score_x100 += (word_len * 100 + 419) / 420 * 100
  }
  if space_run > 0 {
    score_x100 += (space_run + 3) / 4 * 100
  }
  if punct_run > 0 {
    score_x100 += (punct_run + 1) / 2 * 100
  }
  let res = (score_x100 + 99) / 100
  if res < 1 {
    1
  } else {
    res
  }
}

///|
pub fn tokenizer_name() -> String {
  "heuristic:code-aware-v1"
}
