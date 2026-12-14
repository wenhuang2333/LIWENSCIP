///|
fn cmp_occurrence(
  a : @scip_model.Occurrence,
  b : @scip_model.Occurrence,
) -> Int32 {
  let c1 = a.range.start_line.compare(b.range.start_line)
  if c1 != 0 {
    return c1
  }
  let c2 = a.range.start_char.compare(b.range.start_char)
  if c2 != 0 {
    return c2
  }
  let c3 = a.range.end_line.compare(b.range.end_line)
  if c3 != 0 {
    return c3
  }
  let c4 = a.range.end_char.compare(b.range.end_char)
  if c4 != 0 {
    return c4
  }
  a.symbol.compare(b.symbol)
}

///|
fn dedup_occurrences(
  sorted : Array[@scip_model.Occurrence],
) -> Array[@scip_model.Occurrence] {
  let out : Array[@scip_model.Occurrence] = []
  for occ in sorted {
    if out.is_empty() {
      out.push(occ)
    } else {
      let prev = out[out.length() - 1]
      if !(prev.range == occ.range &&
        prev.symbol == occ.symbol &&
        prev.symbol_roles == occ.symbol_roles) {
        out.push(occ)
      }
    }
  }
  out
}

///|
/// Build reusable workspace indexing context from pure memory manifests and `.mbti` contracts.
pub fn build_context(input : WorkspaceInput) -> WorkspaceIndexContext {
  let warnings : Array[String] = []
  let (mod_meta, dep_versions) = load_module_meta(
    input.mod_manifest_name,
    input.mod_manifest_content,
    warnings,
  )
  let pkg_scopes : Map[String, PkgScopeInfo] = Map([])
  for pm in input.pkg_manifests {
    pkg_scopes[pm.pkg_dir] = parse_pkg_scope(mod_meta, pm, warnings)
  }
  let ctx : WorkspaceIndexContext = {
    mod_meta,
    dep_versions,
    pkg_scopes,
    pkg_exports: Map([]),
    pkg_ret_types: Map([]),
    pkg_methods: Map([]),
    method_by_name: Map([]),
    using_aliases: Map([]),
    warnings,
  }
  ingest_mbtis(ctx, input.external_mbtis)
  ctx
}

///|
/// Stage 5: Index a single `.mbt` file into a sorted, deduplicated SCIP `Document`.
pub fn reindex_single_file(
  ctx : WorkspaceIndexContext,
  file : SourceFileInput,
  options~ : IndexOptions = IndexOptions::default(),
) -> (@scip_model.Document, Array[String]) {
  let (impls, reports) = @parser.parse_string(
    file.content,
    name=file.relative_path,
  )
  let file_warnings : Array[String] = []
  for r in reports {
    file_warnings.push(Show::to_string(r))
  }
  let occurrences : Array[@scip_model.Occurrence] = []
  let symbols : Array[@scip_model.SymbolInfo] = []
  collect_declarations(ctx, file, impls, occurrences, symbols)
  resolve_references(ctx, file, impls, occurrences, options)
  occurrences.sort_by(cmp_occurrence)
  let deduped = dedup_occurrences(occurrences)
  let doc : @scip_model.Document = {
    relative_path: file.relative_path,
    language: "MoonBit",
    occurrences: deduped,
    symbols,
    text: if options.embed_document_text {
      file.content
    } else {
      ""
    },
    position_encoding: Utf16,
  }
  (doc, file_warnings)
}

///|
/// Two-pass workspace indexing: Pass 1 populates cross-file declarations; Pass 2 resolves references.
pub fn index_workspace(
  input : WorkspaceInput,
  options~ : IndexOptions = IndexOptions::default(),
) -> (@scip_model.ScipIndex, Array[String]) {
  let ctx = build_context(input)
  let parsed_files : Array[
    (
      SourceFileInput,
      @list.List[@syntax.Impl],
      Array[@scip_model.Occurrence],
      Array[@scip_model.SymbolInfo],
    ),
  ] = []

  // Pass 1: Parse all files and collect declarations + package symbol tables
  for f in input.source_files {
    let (impls, reports) = @parser.parse_string(f.content, name=f.relative_path)
    for r in reports {
      ctx.warnings.push(Show::to_string(r))
    }
    let occurrences : Array[@scip_model.Occurrence] = []
    let symbols : Array[@scip_model.SymbolInfo] = []
    collect_declarations(ctx, f, impls, occurrences, symbols)
    parsed_files.push((f, impls, occurrences, symbols))
  }

  // Pass 2: Scope-aware & local-type-propagated reference resolution across files
  let docs : Array[@scip_model.Document] = []
  for entry in parsed_files {
    let (f, impls, occurrences, symbols) = entry
    resolve_references(ctx, f, impls, occurrences, options)
    occurrences.sort_by(cmp_occurrence)
    let deduped = dedup_occurrences(occurrences)
    docs.push({
      relative_path: f.relative_path,
      language: "MoonBit",
      occurrences: deduped,
      symbols,
      text: if options.embed_document_text {
        f.content
      } else {
        ""
      },
      position_encoding: Utf16,
    })
  }

  let idx : @scip_model.ScipIndex = {
    metadata: {
      version: 0,
      tool_info: { name: "scip-liwen", version: "0.1.0", arguments: [], },
      project_root: input.project_root_uri,
      text_document_encoding: 1,
    },
    documents: docs,
    external_symbols: [],
  }
  (idx, ctx.warnings)
}
