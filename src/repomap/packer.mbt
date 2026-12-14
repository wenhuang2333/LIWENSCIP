///|
#derive(Eq, @debug.Debug)
pub(all) struct RepoMapConfig {
  max_tokens : Int32
  show_line_numbers : Bool
  include_docstrings : Bool
  max_sig_lines : Int32
  backfill_window : Int32
  exclude_focus_files : Bool
  max_candidates : Int32
}

///|
pub fn RepoMapConfig::default() -> RepoMapConfig {
  {
    max_tokens: 4096,
    show_line_numbers: false,
    include_docstrings: false,
    max_sig_lines: 10,
    backfill_window: 32,
    exclude_focus_files: false,
    max_candidates: 2000,
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RepoMapResult {
  content : String
  used_tokens : Int32
  budget_tokens : Int32
  selected_files : Array[String]
  selected_def_count : Int32
  total_source_tokens : Int32
  compression_ratio : Double
}

///|
/// Two-stage exact token-budget packer: monotonic-guarded binary search + value-density backfill.
pub fn compile_repomap(
  graph : @graph.SymbolGraph,
  line_indexes : Map[String, @span.LineIndex],
  ranked_defs : Array[@ppr.RankedDef],
  focus_file_ids : Array[@graph.FileId],
  config : RepoMapConfig,
  total_source_tokens : Int32,
) -> RepoMapResult {
  if config.max_tokens <= 0 || ranked_defs.is_empty() {
    return {
      content: "",
      used_tokens: 0,
      budget_tokens: config.max_tokens,
      selected_files: [],
      selected_def_count: 0,
      total_source_tokens,
      compression_ratio: 1.0,
    }
  }

  let excluded : @set.Set[@graph.FileId] = @set.Set([])
  if config.exclude_focus_files {
    for fid in focus_file_ids {
      excluded.insert(fid)
    }
  }

  let candidates : Array[@ppr.RankedDef] = []
  for item in ranked_defs {
    if excluded.contains(item.def_span.file) {
      continue
    }
    candidates.push(item)
    if candidates.length() >= config.max_candidates {
      break
    }
  }
  let m = candidates.length()
  if m == 0 {
    return {
      content: "",
      used_tokens: 0,
      budget_tokens: config.max_tokens,
      selected_files: [],
      selected_def_count: 0,
      total_source_tokens,
      compression_ratio: 1.0,
    }
  }

  // Fast path: full candidates fit within budget
  let (full_text, full_files) = render_selected_defs(
    graph,
    line_indexes,
    candidates,
    config.show_line_numbers,
    config.max_sig_lines,
  )
  let full_tok = @token_port.count_tokens(full_text)
  if full_tok <= config.max_tokens {
    let ratio = if full_tok > 0 && total_source_tokens > 0 {
      total_source_tokens.to_double() / full_tok.to_double()
    } else {
      1.0
    }
    return {
      content: full_text,
      used_tokens: full_tok,
      budget_tokens: config.max_tokens,
      selected_files: full_files,
      selected_def_count: m,
      total_source_tokens,
      compression_ratio: ratio,
    }
  }

  // Phase 1: Binary search on prefix size
  let mut lo = 0
  let mut hi = m
  let mut best_k = 0
  let mut best_text = ""
  let mut best_files : Array[String] = []
  let mut best_tokens = 0
  while lo < hi {
    let mid = (lo + hi + 1) / 2
    let prefix : Array[@ppr.RankedDef] = []
    for i = 0; i < mid; i = i + 1 {
      prefix.push(candidates[i])
    }
    let (txt, files) = render_selected_defs(
      graph,
      line_indexes,
      prefix,
      config.show_line_numbers,
      config.max_sig_lines,
    )
    let tok = @token_port.count_tokens(txt)
    if tok <= config.max_tokens {
      lo = mid
      if mid > best_k {
        best_k = mid
        best_text = txt
        best_files = files
        best_tokens = tok
      }
    } else {
      hi = mid - 1
    }
  }

  // Phase 2: Value-density greedy backfill
  let chosen : Array[@ppr.RankedDef] = []
  for i = 0; i < best_k; i = i + 1 {
    chosen.push(candidates[i])
  }
  if best_k < m && config.max_tokens - best_tokens >= 24 {
    let win_end = {
      let e = best_k + config.backfill_window
      if e < m {
        e
      } else {
        m
      }
    }
    let window : Array[(@ppr.RankedDef, Double)] = []
    for i = best_k; i < win_end; i = i + 1 {
      let c = candidates[i]
      let est_cost = @token_port.count_tokens(synthesize_signature(c.def_span))
      let density = c.score /
        (if est_cost > 0 { est_cost.to_double() } else { 1.0 })
      window.push((c, density))
    }
    window.sort_by(fn(a, b) { b.1.compare(a.1) })
    let mut tries = 0
    for pair in window {
      if tries >= 12 || config.max_tokens - best_tokens < 16 {
        break
      }
      tries += 1
      chosen.push(pair.0)
      let (txt, files) = render_selected_defs(
        graph,
        line_indexes,
        chosen,
        config.show_line_numbers,
        config.max_sig_lines,
      )
      let tok = @token_port.count_tokens(txt)
      if tok <= config.max_tokens {
        best_text = txt
        best_files = files
        best_tokens = tok
      } else {
        ignore(chosen.pop())
      }
    }
  }

  // Phase 3: Extreme small budget fallback (file paths only, strictly <= max_tokens)
  if best_text.is_empty() {
    let seen_paths : Map[String, Bool] = Map([])
    let acc = StringBuilder()
    let kept_files : Array[String] = []
    for c in candidates {
      let p = graph.file_path(c.def_span.file)
      if seen_paths.contains(p) {
        continue
      }
      seen_paths[p] = true
      let line = if acc.is_empty() { p } else { "\n" + p }
      let next_txt = acc.to_string() + line
      let tok = @token_port.count_tokens(next_txt)
      if tok <= config.max_tokens {
        acc.write_string(line)
        kept_files.push(p)
        best_text = next_txt
        best_files = kept_files.copy()
        best_tokens = tok
      } else if kept_files.is_empty() {
        break
      }
    }
  }

  let ratio = if best_tokens > 0 && total_source_tokens > 0 {
    total_source_tokens.to_double() / best_tokens.to_double()
  } else {
    1.0
  }
  {
    content: best_text,
    used_tokens: best_tokens,
    budget_tokens: config.max_tokens,
    selected_files: best_files,
    selected_def_count: chosen.length(),
    total_source_tokens,
    compression_ratio: ratio,
  }
}
