///|
pub fn SymbolGraph::find_definitions(
  self : SymbolGraph,
  sid : SymId,
) -> Array[DefSpan] {
  self.sym_defs.get(sid).unwrap_or([])
}

///|
pub fn SymbolGraph::find_references(
  self : SymbolGraph,
  sid : SymId,
  include_related_impls~ : Bool = true,
) -> Array[(FileId, RefAgg)] {
  let merged : Map[FileId, RefAgg] = Map([])
  let targets : Array[SymId] = [sid]
  if include_related_impls {
    if self.ref_equiv_edges.get(sid) is Some(eq_map) {
      for other, cnt in eq_map {
        if cnt > 0 {
          targets.push(other)
        }
      }
    }
  }
  for t in targets {
    if self.sym_refs.get(t) is Some(smap) {
      for fid, agg in smap {
        match merged.get(fid) {
          Some(existing) => {
            existing.count += agg.count
            existing.role_mask = existing.role_mask | agg.role_mask
            existing.max_confidence = existing.max_confidence.max(
              agg.max_confidence,
            )
          }
          None =>
            merged[fid] = {
              count: agg.count,
              role_mask: agg.role_mask,
              max_confidence: agg.max_confidence,
            }
        }
      }
    }
  }
  let out : Array[(FileId, RefAgg)] = []
  for fid, agg in merged {
    out.push((fid, agg))
  }
  out
}

///|
pub fn SymbolGraph::find_implementations(
  self : SymbolGraph,
  trait_sid : SymId,
) -> Array[SymId] {
  self.trait_implementors(trait_sid)
}

///|
fn build_call_tree(
  graph : SymbolGraph,
  sid : SymId,
  call_count : Int32,
  direction : CallDirection,
  depth_left : Int32,
  visited : @set.Set[SymId],
  budget_nodes : Ref[Int32],
) -> CallTreeNode {
  let children : Array[CallTreeNode] = []
  if depth_left > 0 && budget_nodes.val > 0 && !visited.contains(sid) {
    visited.insert(sid)
    let neighbors = match direction {
      Outgoing => graph.call_out_map(sid)
      Incoming => graph.call_in_map(sid)
    }
    let sorted : Array[(SymId, Int32)] = []
    for nb, cnt in neighbors {
      sorted.push((nb, cnt))
    }
    sorted.sort_by(fn(a, b) { b.1.compare(a.1) })
    for pair in sorted {
      if budget_nodes.val <= 0 {
        break
      }
      budget_nodes.val -= 1
      children.push(
        build_call_tree(
          graph,
          pair.0,
          pair.1,
          direction,
          depth_left - 1,
          visited,
          budget_nodes,
        ),
      )
    }
    visited.remove(sid)
  }
  { sym: sid, symbol_name: graph.sym_name(sid), call_count, children, }
}

///|
pub fn SymbolGraph::call_hierarchy(
  self : SymbolGraph,
  sid : SymId,
  direction : CallDirection,
  max_depth~ : Int32 = 3,
  max_nodes~ : Int32 = 60,
) -> CallTreeNode {
  let visited : @set.Set[SymId] = @set.Set([])
  let budget = Ref(max_nodes)
  build_call_tree(self, sid, 0, direction, max_depth, visited, budget)
}

///|
pub fn SymbolGraph::search_symbols(
  self : SymbolGraph,
  query : String,
  limit~ : Int32 = 20,
) -> Array[SymId] {
  if query.is_empty() || limit <= 0 {
    return []
  }
  let q_lower = query.to_lower()
  let scored : Array[(Int32, SymId)] = []
  for i = 0; i < self.sym_names.length(); i = i + 1 {
    let sid = SymId(i)
    let full = self.sym_names[i]
    let short_n = self.sym_display_names[i]
    let s_lower = short_n.to_lower()
    let has_def = self.sym_defs.contains(sid)
    let mut score = 0
    if full == query {
      score = 100
    } else if short_n == query {
      score = 90
    } else if s_lower == q_lower {
      score = 80
    } else if s_lower.has_prefix(q_lower) {
      score = 60
    } else if full.to_lower().contains(q_lower) {
      score = 40
    }
    if score > 0 {
      if has_def {
        score += 10
      }
      scored.push((score, sid))
    }
  }
  scored.sort_by(fn(a, b) {
    let c = b.0.compare(a.0)
    if c != 0 {
      c
    } else {
      a.1.0.compare(b.1.0)
    }
  })
  let out : Array[SymId] = []
  for i = 0; i < scored.length() && i < limit; i = i + 1 {
    out.push(scored[i].1)
  }
  out
}
