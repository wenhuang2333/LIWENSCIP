///|
#derive(Eq, @debug.Debug)
pub(all) struct SubgraphNode {
  id : Int32
  path : String
  score : Double
  is_focus : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SubgraphEdge {
  src : Int32
  dst : Int32
  weight : Double
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SubgraphView {
  nodes : Array[SubgraphNode]
  edges : Array[SubgraphEdge]
}

///|
/// Project top-K PPR ranked files and cross-file references into a lightweight graph view for Playground.
pub fn RepoEngine::query_subgraph(
  self : RepoEngine,
  focus_files~ : Array[String] = [],
  focus_symbols~ : Array[String] = [],
  ppr_config~ : @ppr.PprConfig = @ppr.PprConfig::default(),
  top_k_files~ : Int32 = 25,
) -> SubgraphView {
  let (fids, _, file_scores) = self.ensure_ppr(
    focus_files, focus_symbols, ppr_config,
  )
  let focus_set : Map[@graph.FileId, Bool] = Map([])
  for fid in fids {
    focus_set[fid] = true
  }

  let scored : Array[(@graph.FileId, Double)] = []
  for fid, sc in file_scores {
    scored.push((fid, sc))
  }
  scored.sort_by(fn(a, b) { b.1.compare(a.1) })

  let nodes : Array[SubgraphNode] = []
  let kept : Map[@graph.FileId, Bool] = Map([])
  for i = 0; i < scored.length() && i < top_k_files; i = i + 1 {
    let (fid, sc) = scored[i]
    kept[fid] = true
    nodes.push({
      id: fid.0,
      path: self.graph.file_path(fid),
      score: sc,
      is_focus: focus_set.contains(fid),
    })
  }

  let edges : Array[SubgraphEdge] = []
  for node in nodes {
    let u = @graph.FileId(node.id)
    let edge_weights : Map[Int32, Double] = Map([])
    for sid, agg in self.graph.file_ref_map(u) {
      for def_span in self.graph.find_definitions(sid) {
        let v = def_span.file
        if u != v && kept.contains(v) {
          edge_weights[v.0] = edge_weights.get(v.0).unwrap_or(0.0) +
            agg.count.to_double() * agg.max_confidence.weight()
        }
      }
    }
    for dst, w in edge_weights {
      edges.push({ src: u.0, dst, weight: w, })
    }
  }
  { nodes, edges, }
}
