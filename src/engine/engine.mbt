///|
#derive(Eq, @debug.Debug)
pub(all) struct EngineStats {
  epoch : Int32
  active_files : Int32
  defined_symbols : Int32
  total_source_tokens : Int32
  tokenizer : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LoadStats {
  documents : Int32
  external_symbols : Int32
  epoch : Int32
}

///|
/// Unified pure-compute session facade for CLI, MCP Server, and Wasm-GC Playground.
pub struct RepoEngine {
  graph : @graph.SymbolGraph
  docs : Map[String, @scip_model.Document]
  sources : Map[String, String]
  line_indexes : Map[String, @span.LineIndex]
  mut metadata : @scip_model.Metadata
  mut cached_csr : @ppr.CompiledCsr?
  mut cached_idf : Bool
  mut warm_cache : @ppr.WarmStartCache?
  mut cached_ranked_epoch : Int32
  mut cached_ranked_fp : String
  mut cached_ranked_defs : Array[@ppr.RankedDef]
  mut cached_file_scores : Map[@graph.FileId, Double]
  mut total_source_tokens_cache : Int32?
}

///|
pub fn RepoEngine::new() -> RepoEngine {
  {
    graph: @graph.SymbolGraph::new(),
    docs: Map([]),
    sources: Map([]),
    line_indexes: Map([]),
    metadata: @scip_model.Metadata::empty(),
    cached_csr: None,
    cached_idf: true,
    warm_cache: None,
    cached_ranked_epoch: -1,
    cached_ranked_fp: "",
    cached_ranked_defs: [],
    cached_file_scores: Map([]),
    total_source_tokens_cache: None,
  }
}

///|
pub fn RepoEngine::register_source(
  self : RepoEngine,
  relative_path : String,
  source : String,
) -> Unit {
  self.sources[relative_path] = source
  self.line_indexes[relative_path] = @span.LineIndex::new(source)
  self.total_source_tokens_cache = None
}

///|
pub fn RepoEngine::upsert_document(
  self : RepoEngine,
  doc : @scip_model.Document,
  source~ : String = "",
) -> Unit {
  self.docs[doc.relative_path] = doc
  ignore(self.graph.upsert_document(doc))
  let eff_src = if !source.is_empty() { source } else { doc.text }
  if !eff_src.is_empty() {
    self.register_source(doc.relative_path, eff_src)
  }
  self.total_source_tokens_cache = None
}

///|
pub fn RepoEngine::remove_document(
  self : RepoEngine,
  relative_path : String,
) -> Bool {
  self.docs.remove(relative_path)
  self.sources.remove(relative_path)
  self.line_indexes.remove(relative_path)
  self.total_source_tokens_cache = None
  self.graph.remove_document(relative_path)
}

///|
pub fn RepoEngine::load_scip_bytes(
  self : RepoEngine,
  data : Bytes,
) -> LoadStats raise @scip_model.ScipCodecError {
  let doc_count = Ref(0)
  let ext_count = Ref(0)
  @scip_model.decode_index_streaming(data, {
    on_metadata: fn(m) { self.metadata = m },
    on_document: fn(d) {
      self.upsert_document(d)
      doc_count.val += 1
    },
    on_external_symbol: fn(_) { ext_count.val += 1 },
  })
  {
    documents: doc_count.val,
    external_symbols: ext_count.val,
    epoch: self.graph.epoch(),
  }
}

///|
pub fn RepoEngine::load_index(
  self : RepoEngine,
  index : @scip_model.ScipIndex,
) -> LoadStats {
  self.metadata = index.metadata
  for d in index.documents {
    self.upsert_document(d)
  }
  {
    documents: index.documents.length(),
    external_symbols: index.external_symbols.length(),
    epoch: self.graph.epoch(),
  }
}

///|
fn RepoEngine::total_source_tokens(self : RepoEngine) -> Int32 {
  match self.total_source_tokens_cache {
    Some(v) => v
    None => {
      let mut sum = 0
      for _, src in self.sources {
        sum += @token_port.count_tokens(src)
      }
      self.total_source_tokens_cache = Some(sum)
      sum
    }
  }
}

///|
fn RepoEngine::ensure_ppr(
  self : RepoEngine,
  focus_files : Array[String],
  focus_symbols : Array[String],
  ppr_config : @ppr.PprConfig,
) -> (Array[@graph.FileId], Array[@ppr.RankedDef], Map[@graph.FileId, Double]) {
  let fids : Array[@graph.FileId] = []
  for p in focus_files {
    if self.graph.file_id_of(p) is Some(fid) {
      fids.push(fid)
    }
  }
  let sids : Array[@graph.SymId] = []
  for q in focus_symbols {
    for sid in self.graph.search_symbols(q, limit=1) {
      sids.push(sid)
    }
  }
  let query : @ppr.PprQuery = {
    focus_files: fids,
    focus_symbols: sids,
    focus_is_test: false,
  }
  let fp = @ppr.compute_fingerprint(query, ppr_config)

  // Fast path: reuse ranked_defs when dragging Token slider
  if self.cached_ranked_epoch == self.graph.epoch() &&
    self.cached_ranked_fp == fp {
    return (fids, self.cached_ranked_defs, self.cached_file_scores)
  }

  let csr = match self.cached_csr {
    Some(c) if c.epoch == self.graph.epoch() &&
      self.cached_idf == ppr_config.enable_idf => c
    _ => {
      let compiled = @ppr.compile_csr(self.graph, ppr_config)
      self.cached_csr = Some(compiled)
      self.cached_idf = ppr_config.enable_idf
      compiled
    }
  }
  let res = @ppr.run_ppr(
    self.graph,
    csr,
    query,
    ppr_config,
    warm_opt=self.warm_cache,
  )
  self.warm_cache = Some(res.next_warm)
  self.cached_ranked_epoch = self.graph.epoch()
  self.cached_ranked_fp = fp
  self.cached_ranked_defs = res.ranked_defs
  self.cached_file_scores = res.file_scores
  (fids, res.ranked_defs, res.file_scores)
}

///|
pub fn RepoEngine::build_repomap(
  self : RepoEngine,
  focus_files~ : Array[String] = [],
  focus_symbols~ : Array[String] = [],
  ppr_config~ : @ppr.PprConfig = @ppr.PprConfig::default(),
  map_config~ : @repomap.RepoMapConfig = @repomap.RepoMapConfig::default(),
) -> @repomap.RepoMapResult {
  let (fids, ranked_defs, _) = self.ensure_ppr(
    focus_files, focus_symbols, ppr_config,
  )
  @repomap.compile_repomap(
    self.graph,
    self.line_indexes,
    ranked_defs,
    fids,
    map_config,
    self.total_source_tokens(),
  )
}

///|
pub fn RepoEngine::chunk_file(
  self : RepoEngine,
  relative_path : String,
  config~ : @chunker.ChunkConfig = @chunker.ChunkConfig::default(),
) -> Array[@chunker.CodeChunk] {
  match (self.sources.get(relative_path), self.docs.get(relative_path)) {
    (Some(src), Some(doc)) => @chunker.chunk_document(src, doc, config~)
    _ => []
  }
}

///|
pub fn RepoEngine::stats(self : RepoEngine) -> EngineStats {
  {
    epoch: self.graph.epoch(),
    active_files: self.graph.active_file_count(),
    defined_symbols: self.graph.defined_sym_ids().length(),
    total_source_tokens: self.total_source_tokens(),
    tokenizer: @token_port.tokenizer_name(),
  }
}

///|
pub fn RepoEngine::file_paths(self : RepoEngine) -> Array[String] {
  let out : Array[String] = []
  for fid in self.graph.active_file_ids() {
    out.push(self.graph.file_path(fid))
  }
  out.sort()
  out
}
