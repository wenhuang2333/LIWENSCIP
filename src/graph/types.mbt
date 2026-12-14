///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct FileId(Int32)

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct SymId(Int32)

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) enum EdgeConfidence {
  Exact
  ScopedUnique
  Heuristic
}

///|
pub fn EdgeConfidence::weight(self : EdgeConfidence) -> Double {
  match self {
    Exact => 1.0
    ScopedUnique => 0.7
    Heuristic => 0.25
  }
}

///|
pub fn EdgeConfidence::max(
  self : EdgeConfidence,
  other : EdgeConfidence,
) -> EdgeConfidence {
  match (self, other) {
    (Exact, _) | (_, Exact) => Exact
    (ScopedUnique, _) | (_, ScopedUnique) => ScopedUnique
    _ => Heuristic
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DefSpan {
  file : FileId
  sym : SymId
  ident_range : @span.ScipRange
  enclosing_range : @span.ScipRange
  display_name : String
  kind : Int32
  is_test : Bool
  is_generated : Bool
  documentation : Array[String]
  signature_text : String?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RefAgg {
  mut count : Int32
  mut role_mask : Int32
  mut max_confidence : EdgeConfidence
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct ImplContrib {
  implementor : SymId
  target_trait : SymId
  is_reference : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CallDirection {
  Incoming
  Outgoing
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CallTreeNode {
  sym : SymId
  symbol_name : String
  call_count : Int32
  children : Array[CallTreeNode]
}

///|
/// Incremental heterogeneous symbol dependency graph with 4 file-level reverse contribution tables.
pub struct SymbolGraph {
  mut epoch : Int32
  file_paths : Array[String]
  file_ids : Map[String, FileId]
  file_languages : Array[String]
  file_encodings : Array[@span.PositionEncoding]
  active_files : @set.Set[FileId]
  sym_names : Array[String]
  sym_ids : Map[String, SymId]
  sym_kinds : Array[Int32]
  sym_display_names : Array[String]
  sym_defs : Map[SymId, Array[DefSpan]]
  sym_refs : Map[SymId, Map[FileId, RefAgg]]
  call_out : Map[SymId, Map[SymId, Int32]]
  call_in : Map[SymId, Map[SymId, Int32]]
  impl_trait_to_impls : Map[SymId, Map[SymId, Int32]]
  impl_impl_to_traits : Map[SymId, Map[SymId, Int32]]
  ref_equiv_edges : Map[SymId, Map[SymId, Int32]]
  file_defs : Map[FileId, Array[DefSpan]]
  file_refs : Map[FileId, Map[SymId, RefAgg]]
  file_call_contrib : Map[FileId, Array[(SymId, SymId, Int32)]]
  file_impl_contrib : Map[FileId, Array[ImplContrib]]
}

///|
pub fn SymbolGraph::new() -> SymbolGraph {
  {
    epoch: 0,
    file_paths: [],
    file_ids: Map([]),
    file_languages: [],
    file_encodings: [],
    active_files: @set.Set([]),
    sym_names: [],
    sym_ids: Map([]),
    sym_kinds: [],
    sym_display_names: [],
    sym_defs: Map([]),
    sym_refs: Map([]),
    call_out: Map([]),
    call_in: Map([]),
    impl_trait_to_impls: Map([]),
    impl_impl_to_traits: Map([]),
    ref_equiv_edges: Map([]),
    file_defs: Map([]),
    file_refs: Map([]),
    file_call_contrib: Map([]),
    file_impl_contrib: Map([]),
  }
}

///|
pub fn SymbolGraph::epoch(self : SymbolGraph) -> Int32 {
  self.epoch
}

///|
pub fn SymbolGraph::active_file_count(self : SymbolGraph) -> Int32 {
  self.active_files.length()
}

///|
pub fn SymbolGraph::file_path(self : SymbolGraph, fid : FileId) -> String {
  if fid.0 >= 0 && fid.0 < self.file_paths.length() {
    self.file_paths[fid.0]
  } else {
    ""
  }
}

///|
pub fn SymbolGraph::file_id_of(self : SymbolGraph, path : String) -> FileId? {
  match self.file_ids.get(path) {
    Some(fid) => if self.active_files.contains(fid) { Some(fid) } else { None }
    None => None
  }
}

///|
pub fn SymbolGraph::sym_name(self : SymbolGraph, sid : SymId) -> String {
  if sid.0 >= 0 && sid.0 < self.sym_names.length() {
    self.sym_names[sid.0]
  } else {
    ""
  }
}

///|
pub fn SymbolGraph::sym_kind(self : SymbolGraph, sid : SymId) -> Int32 {
  if sid.0 >= 0 && sid.0 < self.sym_kinds.length() {
    self.sym_kinds[sid.0]
  } else {
    0
  }
}

///|
pub fn SymbolGraph::sym_id_of(self : SymbolGraph, symbol : String) -> SymId? {
  self.sym_ids.get(symbol)
}

///|
pub fn SymbolGraph::active_file_ids(self : SymbolGraph) -> Array[FileId] {
  let out : Array[FileId] = []
  for fid in self.active_files {
    out.push(fid)
  }
  out
}

///|
pub fn SymbolGraph::defined_sym_ids(self : SymbolGraph) -> Array[SymId] {
  let out : Array[SymId] = []
  for sid, defs in self.sym_defs {
    if !defs.is_empty() {
      out.push(sid)
    }
  }
  out
}

///|
pub fn SymbolGraph::file_def_list(
  self : SymbolGraph,
  fid : FileId,
) -> Array[DefSpan] {
  self.file_defs.get(fid).unwrap_or([])
}

///|
pub fn SymbolGraph::file_ref_map(
  self : SymbolGraph,
  fid : FileId,
) -> Map[SymId, RefAgg] {
  self.file_refs.get(fid).unwrap_or(Map([]))
}

///|
pub fn SymbolGraph::sym_doc_frequency(self : SymbolGraph, sid : SymId) -> Int32 {
  match self.sym_refs.get(sid) {
    Some(m) => m.length()
    None => 0
  }
}

///|
pub fn SymbolGraph::call_out_map(
  self : SymbolGraph,
  sid : SymId,
) -> Map[SymId, Int32] {
  self.call_out.get(sid).unwrap_or(Map([]))
}

///|
pub fn SymbolGraph::call_in_map(
  self : SymbolGraph,
  sid : SymId,
) -> Map[SymId, Int32] {
  self.call_in.get(sid).unwrap_or(Map([]))
}

///|
pub fn SymbolGraph::trait_implementors(
  self : SymbolGraph,
  trait_sid : SymId,
) -> Array[SymId] {
  let out : Array[SymId] = []
  if self.impl_trait_to_impls.get(trait_sid) is Some(m) {
    for imp, cnt in m {
      if cnt > 0 {
        out.push(imp)
      }
    }
  }
  out
}

///|
pub fn SymbolGraph::all_defs(self : SymbolGraph) -> Array[DefSpan] {
  let out : Array[DefSpan] = []
  for _, defs in self.sym_defs {
    for d in defs {
      out.push(d)
    }
  }
  out
}
