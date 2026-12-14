///|
/// Compute SHA-256 hex digest for incremental index cache invalidation.
pub fn sha256_hex(content : String) -> String {
  let bytes = @utf8.encode(content)
  let digest = @crypto.sha256(bytes[:])
  @crypto.bytes_to_hex_string(digest)
}

///|
fn normalize_rel(p : String) -> String {
  let stripped = if p.has_prefix("./") {
    p.clamped_view(start=2, end=p.length()).to_owned()
  } else {
    p
  }
  stripped.replace_all(old="\\", new="/")
}

///|
fn should_skip_dir(name : String) -> Bool {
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
fn classify_role(rel_path : String) -> @indexer_mbt.FileRole {
  if rel_path.has_suffix("_wbtest.mbt") {
    WhiteboxTest
  } else if rel_path.has_suffix("_test.mbt") {
    BlackboxTest
  } else {
    Normal
  }
}

///|
fn walk_mbt_workspace(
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
      if !should_skip_dir(name) {
        walk_mbt_workspace(full, rel, pkg_dir, pkg_manifests, source_files)
      }
    } else if name.has_suffix(".mbt") {
      let content = @fs.read_file_to_string(full) catch { _ => continue }
      source_files.push({
        relative_path: normalize_rel(rel),
        pkg_dir,
        role: classify_role(rel),
        content,
      })
    }
  }
}

///|
fn collect_mbtis_under(
  abs_dir : String,
  pkg_prefix : String,
  out : Array[@indexer_mbt.MbtiFileInput],
) -> Unit {
  if !@fs.path_exists(abs_dir) {
    return
  }
  let entries = (@fs.read_dir(abs_dir) catch { _ => return }).to_owned()
  entries.sort()
  for name in entries {
    if name == "_build" || name == ".git" || name == "target" {
      continue
    }
    let full = @path.Path(abs_dir).join(@path.Path(name)).to_string()
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      let next_prefix = if pkg_prefix.is_empty() {
        name
      } else {
        pkg_prefix + "/" + name
      }
      collect_mbtis_under(full, next_prefix, out)
    } else if name.has_suffix(".mbti") {
      let content = @fs.read_file_to_string(full) catch { _ => continue }
      out.push({ pkg_path: pkg_prefix, version: "0.1.0", content, })
    }
  }
}

///|
/// Recursively collect `moon.mod*`, `moon.pkg*`, `.mbt` sources, and `.mooncakes`/core `.mbti` contracts.
pub fn scan_moonbit_workspace(root : String) -> @indexer_mbt.WorkspaceInput {
  let mod_path = @path.Path(root).join(@path.Path("moon.mod")).to_string()
  let (mod_name, mod_content) = if @fs.path_exists(mod_path) {
    let txt = @fs.read_file_to_string(mod_path) catch { _ => "" }
    ("moon.mod", txt)
  } else {
    let json_path = @path.Path(root)
      .join(@path.Path("moon.mod.json"))
      .to_string()
    let txt = @fs.read_file_to_string(json_path) catch { _ => "{}" }
    ("moon.mod.json", txt)
  }
  let pkg_manifests : Array[@indexer_mbt.PkgManifestInput] = []
  let source_files : Array[@indexer_mbt.SourceFileInput] = []
  walk_mbt_workspace(root, "", "", pkg_manifests, source_files)

  let external_mbtis : Array[@indexer_mbt.MbtiFileInput] = []
  let mooncakes_dir = @path.Path(root)
    .join(@path.Path(".mooncakes"))
    .to_string()
  collect_mbtis_under(mooncakes_dir, "", external_mbtis)
  if @env.get_env_var("HOME") is Some(home) {
    let core_dir = @path.Path(home)
      .join(@path.Path(".moon/lib/core"))
      .to_string()
    collect_mbtis_under(core_dir, "moonbitlang/core", external_mbtis)
  }

  let _ = @indexer_ts.LangProfile::typescript()
  {
    project_root_uri: "file://" + root,
    mod_manifest_name: mod_name,
    mod_manifest_content: mod_content,
    pkg_manifests,
    external_mbtis,
    source_files,
  }
}

///|
/// Index a MoonBit workspace with `.liwenscip/` SHA-256 incremental document cache.
pub fn index_with_cache(
  root : String,
  input : @indexer_mbt.WorkspaceInput,
  options : @indexer_mbt.IndexOptions,
  use_cache : Bool,
) -> (@scip_model.ScipIndex, Array[String], Int32, Int32) {
  let cache_dir = @path.Path(root).join(@path.Path(".liwenscip")).to_string()
  let manifest_file = @path.Path(cache_dir)
    .join(@path.Path("cache.json"))
    .to_string()
  let prev_scip_file = @path.Path(cache_dir)
    .join(@path.Path("last_index.scip"))
    .to_string()

  // Compute manifest fingerprint covering mod + pkg manifests
  let mf_buf = StringBuilder()
  mf_buf.write_string(input.mod_manifest_name)
  mf_buf.write_string(input.mod_manifest_content)
  for pm in input.pkg_manifests {
    mf_buf.write_string(pm.pkg_dir + ":" + pm.content)
  }
  let manifest_hash = sha256_hex(mf_buf.to_string())

  let mut cached_hashes : Map[String, String] = Map([])
  let mut cached_docs : Map[String, @scip_model.Document] = Map([])
  if use_cache &&
    @fs.path_exists(manifest_file) &&
    @fs.path_exists(prev_scip_file) {
    let raw_json = @fs.read_file_to_string(manifest_file) catch { _ => "" }
    let parsed_cache = @json.parse(raw_json) catch { _ => @json.Json::null() }
    if parsed_cache is Object(obj) {
      if obj.get("manifest_hash") is Some(String(mh)) && mh == manifest_hash {
        if obj.get("files") is Some(Object(fobj)) {
          let m : Map[String, String] = Map([])
          for k, v in fobj {
            if v is String(h) {
              m[k] = h
            }
          }
          cached_hashes = m
        }
        let prev_bytes = @fs.read_file_to_bytes(prev_scip_file) catch {
          _ => b""
        }
        if prev_bytes.length() > 0 {
          let prev_idx = @scip_model.decode_index(prev_bytes) catch {
            _ =>
              {
                metadata: @scip_model.Metadata::empty(),
                documents: [],
                external_symbols: [],
              }
          }
          let dmap : Map[String, @scip_model.Document] = Map([])
          for d in prev_idx.documents {
            dmap[d.relative_path] = d
          }
          cached_docs = dmap
        }
      }
    }
  }

  let file_hashes : Map[String, String] = Map([])
  let mut cache_hits = 0
  let mut reindexed = 0
  let warnings : Array[String] = []
  let idx = if cached_docs.is_empty() {
    let (full_idx, w) = @indexer_mbt.index_workspace(input, options~)
    for msg in w {
      warnings.push(msg)
    }
    for sf in input.source_files {
      file_hashes[sf.relative_path] = sha256_hex(sf.content)
    }
    reindexed = input.source_files.length()
    full_idx
  } else {
    let ctx = @indexer_mbt.build_context(input)
    let docs : Array[@scip_model.Document] = []
    for sf in input.source_files {
      let h = sha256_hex(sf.content)
      file_hashes[sf.relative_path] = h
      if cached_hashes.get(sf.relative_path) == Some(h) &&
        cached_docs.get(sf.relative_path) is Some(prev_doc) {
        docs.push(prev_doc)
        cache_hits += 1
      } else {
        let (doc, w) = @indexer_mbt.reindex_single_file(ctx, sf, options~)
        docs.push(doc)
        reindexed += 1
        for msg in w {
          warnings.push(msg)
        }
      }
    }
    {
      metadata: {
        version: 0,
        tool_info: { name: "scip-liwen", version: "0.1.0", arguments: [], },
        project_root: input.project_root_uri,
        text_document_encoding: 1,
      },
      documents: docs,
      external_symbols: [],
    }
  }

  if use_cache {
    if !@fs.path_exists(cache_dir) {
      @fs.create_dir(cache_dir) catch {
        _ => ()
      }
    }
    let fjson : Map[String, @json.Json] = Map([])
    for k, v in file_hashes {
      fjson[k] = @json.Json::string(v)
    }
    let meta_json : @json.Json = {
      "manifest_hash": @json.Json::string(manifest_hash),
      "files": @json.Json::object(fjson),
    }
    @fs.write_string_to_file(manifest_file, meta_json.stringify()) catch {
      _ => ()
    }
    let encoded = @scip_model.encode_index(idx)
    @fs.write_bytes_to_file(prev_scip_file, encoded) catch {
      _ => ()
    }
  }
  (idx, warnings, cache_hits, reindexed)
}

///|
/// Load a `.scip` binary index from disk into `RepoEngine`, optionally registering local source texts.
pub fn load_scip_file(
  eng : @engine.RepoEngine,
  index_path : String,
  source_root~ : String = "",
) -> @engine.LoadStats {
  let raw = @fs.read_file_to_bytes(index_path) catch {
    e =>
      abort("Failed to read index " + index_path + ": " + @debug.to_string(e))
  }
  let st = eng.load_scip_bytes(raw) catch {
    e =>
      abort("Failed to decode SCIP " + index_path + ": " + Show::to_string(e))
  }
  if !source_root.is_empty() {
    for rel in eng.file_paths() {
      let full = @path.Path(source_root).join(@path.Path(rel)).to_string()
      if @fs.path_exists(full) {
        let src = @fs.read_file_to_string(full) catch { _ => continue }
        eng.register_source(rel, src)
      }
    }
  }
  st
}
