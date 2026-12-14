///|
priv struct OccEvent {
  sym : SymId
  range : @span.ScipRange
  eff_range : @span.ScipRange
  is_def : Bool
  has_enclosing : Bool
}

///|
fn cmp_occ_event(a : OccEvent, b : OccEvent) -> Int32 {
  let c1 = a.eff_range.start_line.compare(b.eff_range.start_line)
  if c1 != 0 {
    return c1
  }
  let c2 = a.eff_range.start_char.compare(b.eff_range.start_char)
  if c2 != 0 {
    return c2
  }
  // Larger enclosing span first
  let c3 = b.eff_range.end_line.compare(a.eff_range.end_line)
  if c3 != 0 {
    return c3
  }
  let c4 = b.eff_range.end_char.compare(a.eff_range.end_char)
  if c4 != 0 {
    return c4
  }
  // Definitions before references at identical spans
  if a.is_def == b.is_def {
    a.sym.0.compare(b.sym.0)
  } else if a.is_def {
    -1
  } else {
    1
  }
}

///|
/// O(N log N) deterministic interval-stack derivation of Caller -> Callee edges from `enclosing_range`.
fn derive_calls_for_doc(
  graph : SymbolGraph,
  occurrences : Array[@scip_model.Occurrence],
) -> Array[(SymId, SymId, Int32)] {
  let events : Array[OccEvent] = []
  for occ in occurrences {
    if occ.symbol.is_empty() || @scip_symbol.is_local_fast(occ.symbol) {
      continue
    }
    let sym = graph.intern_sym(occ.symbol)
    let is_def = occ.symbol_roles.is_definition()
    let (eff, has_enc) = match occ.enclosing_range {
      Some(er) => (er, true)
      None => (occ.range, false)
    }
    events.push({
      sym,
      range: occ.range,
      eff_range: eff,
      is_def,
      has_enclosing: has_enc,
    })
  }
  events.sort_by(cmp_occ_event)

  let stack : Array[(SymId, @span.ScipRange)] = []
  let pair_counts : Map[(SymId, SymId), Int32] = Map([])
  for ev in events {
    while !stack.is_empty() && !stack[stack.length() - 1].1.contains(ev.range) {
      ignore(stack.pop())
    }
    if ev.is_def {
      if ev.has_enclosing {
        stack.push((ev.sym, ev.eff_range))
      }
    } else if !stack.is_empty() {
      let caller = stack[stack.length() - 1].0
      if caller != ev.sym {
        let key = (caller, ev.sym)
        pair_counts[key] = pair_counts.get(key).unwrap_or(0) + 1
      }
    }
  }
  let out : Array[(SymId, SymId, Int32)] = []
  for pair, cnt in pair_counts {
    out.push((pair.0, pair.1, cnt))
  }
  out
}
