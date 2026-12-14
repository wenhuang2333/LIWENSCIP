///|
fn extract_string_arg(args : @json.Json, key : String) -> String? {
  match args {
    Object(obj) =>
      match obj.get(key) {
        Some(String(s)) => Some(s)
        _ => None
      }
    _ => None
  }
}

///|
fn extract_bool_arg(
  args : @json.Json,
  key : String,
  default_val : Bool,
) -> Bool {
  match args {
    Object(obj) =>
      match obj.get(key) {
        Some(True) => true
        Some(False) => false
        _ => default_val
      }
    _ => default_val
  }
}

///|
fn extract_string_array_arg(args : @json.Json, key : String) -> Array[String] {
  let out : Array[String] = []
  match args {
    Object(obj) =>
      match obj.get(key) {
        Some(Array(arr)) =>
          for v in arr {
            match v {
              String(s) => out.push(s)
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
fn extract_int_arg(
  args : @json.Json,
  key : String,
  default_val : Int32,
) -> Int32 {
  match args {
    Object(obj) =>
      match obj.get(key) {
        Some(Number(n, ..)) => n.to_int()
        _ => default_val
      }
    _ => default_val
  }
}

///|
fn mcp_should_skip_dir(name : String) -> Bool {
  match name {
    ".git"
    | "_build"
    | "target"
    | "node_modules"
    | ".mooncakes"
    | ".liwenscip"
    | "web" => true
    _ => false
  }
}

///|
fn mcp_classify_role(rel : String) -> @indexer_mbt.FileRole {
  if rel.has_suffix("_wbtest.mbt") {
    WhiteboxTest
  } else if rel.has_suffix("_test.mbt") {
    BlackboxTest
  } else {
    Normal
  }
}

///|
fn mcp_walk_dir(
  abs_dir : String,
  rel_dir : String,
  cur_pkg_dir : String,
  pkg_manifests : Array[@indexer_mbt.PkgManifestInput],
  source_files : Array[@indexer_mbt.SourceFileInput],
) -> Unit {
  let entries = (@fs.read_dir(abs_dir) catch { _ => return }).to_owned()
  entries.sort()
  let mut pkg_dir = cur_pkg_dir
  for name in entries {
    if name == "moon.pkg" || name == "moon.pkg.json" {
      let full = @path.Path(abs_dir).join(@path.Path(name)).to_string()
      let content = @fs.read_file_to_string(full) catch { _ => "" }
      pkg_dir = rel_dir
      pkg_manifests.push({ pkg_dir, filename: name, content, })
      break
    }
  }
  for name in entries {
    let full = @path.Path(abs_dir).join(@path.Path(name)).to_string()
    let rel = if rel_dir.is_empty() { name } else { rel_dir + "/" + name }
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      if !mcp_should_skip_dir(name) {
        mcp_walk_dir(full, rel, pkg_dir, pkg_manifests, source_files)
      }
    } else if name.has_suffix(".mbt") {
      let content = @fs.read_file_to_string(full) catch { _ => continue }
      source_files.push({
        relative_path: rel,
        pkg_dir,
        role: mcp_classify_role(rel),
        content,
      })
    }
  }
}

///|
pub fn init_workspace_engine(
  workspace_root : String,
  index_path : String,
) -> (
  @engine.RepoEngine,
  @indexer_mbt.WorkspaceIndexContext,
  Map[String, String],
) {
  let eng = @engine.RepoEngine::new()
  let mod_path = @path.Path(workspace_root)
    .join(@path.Path("moon.mod"))
    .to_string()
  let (mod_name, mod_content) = if @fs.path_exists(mod_path) {
    ("moon.mod", @fs.read_file_to_string(mod_path) catch { _ => "" })
  } else {
    let jp = @path.Path(workspace_root)
      .join(@path.Path("moon.mod.json"))
      .to_string()
    ("moon.mod.json", @fs.read_file_to_string(jp) catch { _ => "{}" })
  }
  let pkg_manifests : Array[@indexer_mbt.PkgManifestInput] = []
  let source_files : Array[@indexer_mbt.SourceFileInput] = []
  mcp_walk_dir(workspace_root, "", "", pkg_manifests, source_files)

  let input : @indexer_mbt.WorkspaceInput = {
    project_root_uri: "file://" + workspace_root,
    mod_manifest_name: mod_name,
    mod_manifest_content: mod_content,
    pkg_manifests,
    external_mbtis: [],
    source_files,
  }
  let ctx = @indexer_mbt.build_context(input)
  let file_pkg_map : Map[String, String] = Map([])
  for sf in source_files {
    file_pkg_map[sf.relative_path] = sf.pkg_dir
  }

  if !index_path.is_empty() && @fs.path_exists(index_path) {
    let raw = @fs.read_file_to_bytes(index_path) catch { _ => b"" }
    if raw.length() > 0 {
      ignore(
        eng.load_scip_bytes(raw) catch {
          _ => { documents: 0, external_symbols: 0, epoch: 0, }
        },
      )
      for sf in source_files {
        eng.register_source(sf.relative_path, sf.content)
      }
      return (eng, ctx, file_pkg_map)
    }
  }

  let (idx, _) = @indexer_mbt.index_workspace(input, options={
    ..@indexer_mbt.IndexOptions::default(),
    embed_document_text: true,
  })
  ignore(eng.load_index(idx))
  (eng, ctx, file_pkg_map)
}

///|
pub fn handle_repo_map(
  eng : @engine.RepoEngine,
  args : @json.Json,
) -> @types.ToolResult {
  let focus_files = extract_string_array_arg(args, "focus_files")
  let focus_symbols = extract_string_array_arg(args, "focus_symbols")
  let exclude_focus = extract_bool_arg(args, "exclude_focus_files", true)
  let show_lines = extract_bool_arg(args, "show_line_numbers", true)
  let raw_budget = extract_int_arg(args, "max_tokens", 4096)
  let max_tokens = if raw_budget < 256 {
    256
  } else if raw_budget > 32768 {
    32768
  } else {
    raw_budget
  }
  let res = eng.build_repomap(
    focus_files~,
    focus_symbols~,
    ppr_config=@ppr.PprConfig::default(),
    map_config={
      ..@repomap.RepoMapConfig::default(),
      max_tokens,
      exclude_focus_files: exclude_focus,
      show_line_numbers: show_lines,
    },
  )
  let files_j : Array[@json.Json] = []
  for f in res.selected_files {
    files_j.push(@json.Json::string(f))
  }
  let payload : @json.Json = {
    "used_tokens": @json.Json::number(res.used_tokens.to_double()),
    "budget_tokens": @json.Json::number(res.budget_tokens.to_double()),
    "compression_ratio": @json.Json::number(res.compression_ratio),
    "selected_files": @json.Json::array(files_j),
    "content": @json.Json::string(res.content),
  }
  @types.ToolResult::structured(payload, content=[
    @types.ContentBlock::text(res.content),
  ])
}

///|
pub fn handle_find_symbol_refs(
  eng : @engine.RepoEngine,
  args : @json.Json,
) -> @types.ToolResult {
  let query = extract_string_arg(args, "symbol_query").unwrap_or("")
  let include_rel = extract_bool_arg(args, "include_related_impls", true)
  let raw_limit = extract_int_arg(args, "limit", 40)
  let limit = if raw_limit < 1 {
    1
  } else if raw_limit > 200 {
    200
  } else {
    raw_limit
  }
  let hits = eng.graph.search_symbols(query, limit=3)
  if hits.is_empty() {
    return @types.ToolResult::text("No matching symbol found for: " + query)
  }
  let sid = hits[0]
  let defs_j : Array[@json.Json] = []
  for d in eng.graph.find_definitions(sid) {
    defs_j.push({
      "file": @json.Json::string(eng.graph.file_path(d.file)),
      "line": @json.Json::number((d.ident_range.start_line + 1).to_double()),
      "name": @json.Json::string(d.display_name),
    })
  }
  let refs_j : Array[@json.Json] = []
  let refs = eng.graph.find_references(sid, include_related_impls=include_rel)
  for i = 0; i < refs.length() && i < limit; i = i + 1 {
    let (fid, agg) = refs[i]
    refs_j.push({
      "file": @json.Json::string(eng.graph.file_path(fid)),
      "count": @json.Json::number(agg.count.to_double()),
    })
  }
  let payload : @json.Json = {
    "symbol": @json.Json::string(eng.graph.sym_name(sid)),
    "definitions": @json.Json::array(defs_j),
    "references": @json.Json::array(refs_j),
  }
  @types.ToolResult::structured(payload, content=[
    @types.ContentBlock::text(payload.stringify()),
  ])
}

///|
fn call_tree_to_json(node : @graph.CallTreeNode) -> @json.Json {
  let children_j : Array[@json.Json] = []
  for ch in node.children {
    children_j.push(call_tree_to_json(ch))
  }
  {
    "symbol": @json.Json::string(node.symbol_name),
    "call_count": @json.Json::number(node.call_count.to_double()),
    "children": @json.Json::array(children_j),
  }
}

///|
pub fn handle_call_hierarchy(
  eng : @engine.RepoEngine,
  args : @json.Json,
) -> @types.ToolResult {
  let query = extract_string_arg(args, "symbol_query").unwrap_or("")
  let dir_str = extract_string_arg(args, "direction").unwrap_or("outgoing")
  let dir : @graph.CallDirection = if dir_str == "incoming" {
    Incoming
  } else {
    Outgoing
  }
  let depth = extract_int_arg(args, "depth", 3)
  let safe_depth = if depth < 1 { 1 } else if depth > 6 { 6 } else { depth }
  let max_nodes = extract_int_arg(args, "max_nodes", 60)
  let safe_nodes = if max_nodes < 1 {
    1
  } else if max_nodes > 200 {
    200
  } else {
    max_nodes
  }
  let hits = eng.graph.search_symbols(query, limit=1)
  if hits.is_empty() {
    return @types.ToolResult::text("No matching symbol found for: " + query)
  }
  let tree = eng.graph.call_hierarchy(
    hits[0],
    dir,
    max_depth=safe_depth,
    max_nodes=safe_nodes,
  )
  let payload = call_tree_to_json(tree)
  @types.ToolResult::structured(payload, content=[
    @types.ContentBlock::text(payload.stringify()),
  ])
}

///|
pub fn handle_symbol_outline(
  workspace_root : String,
  eng : @engine.RepoEngine,
  args : @json.Json,
) -> @types.ToolResult {
  let rel = extract_string_arg(args, "relative_path").unwrap_or("")
  match validate_workspace_relative_path(workspace_root, rel) {
    Err(msg) => @types.ToolResult::error(msg)
    Ok(_) =>
      match eng.graph.file_id_of(rel) {
        None => @types.ToolResult::error("File not indexed: " + rel)
        Some(fid) => {
          let items : Array[@json.Json] = []
          for d in eng.graph.file_def_list(fid) {
            items.push({
              "name": @json.Json::string(d.display_name),
              "kind": @json.Json::number(d.kind.to_double()),
              "start_line": @json.Json::number(
                (d.enclosing_range.start_line + 1).to_double(),
              ),
              "end_line": @json.Json::number(
                (d.enclosing_range.end_line + 1).to_double(),
              ),
              "symbol": @json.Json::string(eng.graph.sym_name(d.sym)),
            })
          }
          let payload : @json.Json = {
            "relative_path": @json.Json::string(rel),
            "definitions": @json.Json::array(items),
          }
          @types.ToolResult::structured(payload, content=[
            @types.ContentBlock::text(payload.stringify()),
          ])
        }
      }
  }
}

///|
pub fn handle_notify_file_changed(
  workspace_root : String,
  eng : @engine.RepoEngine,
  ctx : @indexer_mbt.WorkspaceIndexContext,
  file_pkg_map : Map[String, String],
  args : @json.Json,
) -> @types.ToolResult {
  let rel = extract_string_arg(args, "relative_path").unwrap_or("")
  match validate_workspace_relative_path(workspace_root, rel) {
    Err(msg) => @types.ToolResult::error(msg)
    Ok(abs_path) => {
      if !@fs.path_exists(abs_path) {
        let removed = eng.remove_document(rel)
        let payload : @json.Json = {
          "status": @json.Json::string(
            if removed {
              "removed"
            } else {
              "not_found"
            },
          ),
          "epoch": @json.Json::number(eng.graph.epoch().to_double()),
        }
        return @types.ToolResult::structured(payload, content=[
          @types.ContentBlock::text(payload.stringify()),
        ])
      }
      let src = @fs.read_file_to_string(abs_path) catch {
        e =>
          return @types.ToolResult::error("Read failed: " + @debug.to_string(e))
      }
      let pkg_dir = match file_pkg_map.get(rel) {
        Some(p) => p
        None =>
          match rel.rev_find("/") {
            Some(idx) => rel.clamped_view(start=0, end=idx).to_owned()
            None => ""
          }
      }
      let (doc, warns) = @indexer_mbt.reindex_single_file(
        ctx,
        {
          relative_path: rel,
          pkg_dir,
          role: mcp_classify_role(rel),
          content: src,
        },
        options={
          ..@indexer_mbt.IndexOptions::default(),
          embed_document_text: true,
        },
      )
      eng.upsert_document(doc, source=src)
      let payload : @json.Json = {
        "status": @json.Json::string("reindexed"),
        "relative_path": @json.Json::string(rel),
        "epoch": @json.Json::number(eng.graph.epoch().to_double()),
        "occurrences": @json.Json::number(doc.occurrences.length().to_double()),
        "warnings": @json.Json::number(warns.length().to_double()),
      }
      @types.ToolResult::structured(payload, content=[
        @types.ContentBlock::text(payload.stringify()),
      ])
    }
  }
}

///|
pub fn handle_index_status(
  workspace_root : String,
  eng : @engine.RepoEngine,
) -> @types.ToolResult {
  let st = eng.stats()
  let payload : @json.Json = {
    "workspace_root": @json.Json::string(workspace_root),
    "epoch": @json.Json::number(st.epoch.to_double()),
    "active_files": @json.Json::number(st.active_files.to_double()),
    "defined_symbols": @json.Json::number(st.defined_symbols.to_double()),
    "total_source_tokens": @json.Json::number(
      st.total_source_tokens.to_double(),
    ),
    "tokenizer": @json.Json::string(st.tokenizer),
  }
  @types.ToolResult::structured(payload, content=[
    @types.ContentBlock::text(payload.stringify()),
  ])
}
