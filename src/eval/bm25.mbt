///|
/// Tokenize source text into lowercase identifier/keyword terms for Okapi BM25 baseline.
pub fn tokenize_terms(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  let mut has_chars = false
  for ch in text {
    let is_alnum = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '_'
    if is_alnum {
      let lower = if ch >= 'A' && ch <= 'Z' {
        (ch.to_int() + 32).unsafe_to_char()
      } else {
        ch
      }
      buf.write_char(lower)
      has_chars = true
    } else if has_chars {
      out.push(buf.to_string())
      buf.reset()
      has_chars = false
    }
  }
  if has_chars {
    out.push(buf.to_string())
  }
  out
}

///|
/// Score candidate files using Okapi BM25 (k1=1.5, b=0.75) against `query_text`.
pub fn rank_bm25(
  corpus : Map[String, String],
  query_text : String,
  exclude_path : String,
) -> Array[(String, Double)] {
  let n_docs = corpus.length()
  if n_docs == 0 {
    return []
  }
  let doc_terms : Map[String, Map[String, Int32]] = Map([])
  let doc_lens : Map[String, Int32] = Map([])
  let df : Map[String, Int32] = Map([])
  let mut total_len = 0

  for path, src in corpus {
    let terms = tokenize_terms(src)
    doc_lens[path] = terms.length()
    total_len += terms.length()
    let tf : Map[String, Int32] = Map([])
    for t in terms {
      tf[t] = tf.get(t).unwrap_or(0) + 1
    }
    for t, _ in tf {
      df[t] = df.get(t).unwrap_or(0) + 1
    }
    doc_terms[path] = tf
  }

  let avgdl = total_len.to_double() / n_docs.to_double()
  let q_terms = tokenize_terms(query_text)
  let q_unique : @set.Set[String] = @set.Set([])
  for t in q_terms {
    q_unique.insert(t)
  }

  let k1 = 1.5
  let b = 0.75
  let scores : Array[(String, Double)] = []
  for path, tf_map in doc_terms {
    if path == exclude_path {
      continue
    }
    let dl = doc_lens.get(path).unwrap_or(0).to_double()
    let mut s = 0.0
    for qt in q_unique {
      let tf = tf_map.get(qt).unwrap_or(0).to_double()
      if tf <= 0.0 {
        continue
      }
      let df_q = df.get(qt).unwrap_or(0).to_double()
      let idf = @math.ln((n_docs.to_double() - df_q + 0.5) / (df_q + 0.5) + 1.0)
      let num = tf * (k1 + 1.0)
      let den = tf + k1 * (1.0 - b + b * (dl / avgdl))
      s += idf * (num / den)
    }
    scores.push((path, s))
  }
  scores.sort_by(fn(a, b) { b.1.compare(a.1) })
  scores
}
