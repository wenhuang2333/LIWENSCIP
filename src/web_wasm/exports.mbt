///|
priv struct SessionSlot {
  eng : @engine.RepoEngine
  mut pending_buf : FixedArray[Byte]
  mut pending_pos : Int32
}

///|
let sessions : Array[SessionSlot?] = []

///|
fn get_slot(handle : Int32) -> SessionSlot? {
  if handle >= 0 && handle < sessions.length() {
    sessions[handle]
  } else {
    None
  }
}

///|
#export_name("liwenscip_create")
pub fn create_session() -> Int32 {
  let id = sessions.length()
  sessions.push(
    Some({
      eng: @engine.RepoEngine::new(),
      pending_buf: FixedArray::make(0, b'\x00'),
      pending_pos: 0,
    }),
  )
  id
}

///|
#export_name("liwenscip_destroy")
pub fn destroy_session(handle : Int32) -> Unit {
  if handle >= 0 && handle < sessions.length() {
    sessions[handle] = None
  }
}

///|
#export_name("liwenscip_scip_begin")
pub fn scip_begin(handle : Int32, total_bytes : Int32) -> Unit {
  if get_slot(handle) is Some(slot) {
    let safe_len = if total_bytes < 0 { 0 } else { total_bytes }
    slot.pending_buf = FixedArray::make(safe_len, b'\x00')
    slot.pending_pos = 0
  }
}

///|
#export_name("liwenscip_scip_push_chunk")
pub fn scip_push_chunk(handle : Int32, latin1_chunk : String) -> Int32 {
  match get_slot(handle) {
    Some(slot) => {
      let n = latin1_chunk.length()
      for i = 0
          i < n && slot.pending_pos < slot.pending_buf.length()
          i = i + 1 {
        slot.pending_buf[slot.pending_pos] = (latin1_chunk.at(i).to_int() & 0xFF).to_byte()
        slot.pending_pos += 1
      }
      slot.pending_pos
    }
    None => -1
  }
}

///|
#export_name("liwenscip_scip_finish")
pub fn scip_finish(handle : Int32) -> String {
  match get_slot(handle) {
    Some(slot) => {
      let raw = Bytes::from_array(slot.pending_buf[:slot.pending_pos])
      slot.pending_buf = FixedArray::make(0, b'\x00')
      slot.pending_pos = 0
      let loaded = slot.eng.load_scip_bytes(raw) catch {
        e => {
          let err_json : @json.Json = {
            "ok": @json.Json::boolean(false),
            "error": @json.Json::string(Show::to_string(e)),
          }
          return err_json.stringify()
        }
      }
      let st = slot.eng.stats()
      let files_json : Array[@json.Json] = []
      for p in slot.eng.file_paths() {
        files_json.push(@json.Json::string(p))
      }
      let out : @json.Json = {
        "ok": @json.Json::boolean(true),
        "documents": @json.Json::number(loaded.documents.to_double()),
        "active_files": @json.Json::number(st.active_files.to_double()),
        "defined_symbols": @json.Json::number(st.defined_symbols.to_double()),
        "file_tree": @json.Json::array(files_json),
      }
      out.stringify()
    }
    None => "{\"ok\":false,\"error\":\"invalid_handle\"}"
  }
}

///|
#export_name("liwenscip_register_source")
pub fn register_source(handle : Int32, path : String, text : String) -> Bool {
  match get_slot(handle) {
    Some(slot) => {
      slot.eng.register_source(path, text)
      true
    }
    None => false
  }
}

///|
fn parse_string_list(
  obj : Map[String, @json.Json],
  key : String,
) -> Array[String] {
  let out : Array[String] = []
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
  out
}

///|
#export_name("liwenscip_repo_map")
pub fn query_repo_map(handle : Int32, req_json : String) -> String {
  match get_slot(handle) {
    Some(slot) => {
      let parsed = @json.parse(req_json) catch {
        _ => @json.Json::object(Map([]))
      }
      let mut focus_files : Array[String] = []
      let mut focus_symbols : Array[String] = []
      let mut max_tokens = 4096
      let mut enable_idf = true
      let mut exclude_focus = false
      let mut show_line_numbers = false
      if parsed is Object(obj) {
        focus_files = parse_string_list(obj, "focus_files")
        focus_symbols = parse_string_list(obj, "focus_symbols")
        if obj.get("max_tokens") is Some(Number(n, ..)) {
          max_tokens = n.to_int()
        }
        if obj.get("enable_idf") is Some(True) {
          enable_idf = true
        } else if obj.get("enable_idf") is Some(False) {
          enable_idf = false
        }
        if obj.get("exclude_focus") is Some(True) {
          exclude_focus = true
        }
        if obj.get("show_line_numbers") is Some(True) {
          show_line_numbers = true
        }
      }
      let res = slot.eng.build_repomap(
        focus_files~,
        focus_symbols~,
        ppr_config={ ..@ppr.PprConfig::default(), enable_idf, },
        map_config={
          ..@repomap.RepoMapConfig::default(),
          max_tokens,
          exclude_focus_files: exclude_focus,
          show_line_numbers,
        },
      )
      let out : @json.Json = {
        "used_tokens": @json.Json::number(res.used_tokens.to_double()),
        "budget_tokens": @json.Json::number(res.budget_tokens.to_double()),
        "compression_ratio": @json.Json::number(res.compression_ratio),
        "content": @json.Json::string(res.content),
      }
      out.stringify()
    }
    None => "{\"used_tokens\":0,\"content\":\"\"}"
  }
}

///|
#export_name("liwenscip_subgraph")
pub fn query_subgraph(handle : Int32, req_json : String) -> String {
  match get_slot(handle) {
    Some(slot) => {
      let parsed = @json.parse(req_json) catch {
        _ => @json.Json::object(Map([]))
      }
      let mut focus_files : Array[String] = []
      let mut focus_symbols : Array[String] = []
      let mut enable_idf = true
      if parsed is Object(obj) {
        focus_files = parse_string_list(obj, "focus_files")
        focus_symbols = parse_string_list(obj, "focus_symbols")
        if obj.get("enable_idf") is Some(False) {
          enable_idf = false
        }
      }
      let view = slot.eng.query_subgraph(focus_files~, focus_symbols~, ppr_config={
        ..@ppr.PprConfig::default(),
        enable_idf,
      })
      let nodes_j : Array[@json.Json] = []
      for n in view.nodes {
        nodes_j.push({
          "id": @json.Json::number(n.id.to_double()),
          "path": @json.Json::string(n.path),
          "score": @json.Json::number(n.score),
          "is_focus": @json.Json::boolean(n.is_focus),
        })
      }
      let edges_j : Array[@json.Json] = []
      for e in view.edges {
        edges_j.push({
          "src": @json.Json::number(e.src.to_double()),
          "dst": @json.Json::number(e.dst.to_double()),
          "weight": @json.Json::number(e.weight),
        })
      }
      let out : @json.Json = {
        "nodes": @json.Json::array(nodes_j),
        "edges": @json.Json::array(edges_j),
      }
      out.stringify()
    }
    None => "{\"nodes\":[],\"edges\":[]}"
  }
}

///|
#export_name("liwenscip_refs")
pub fn query_refs(
  handle : Int32,
  query : String,
  _mode : String,
  depth : Int32,
) -> String {
  match get_slot(handle) {
    Some(slot) => {
      let hits = slot.eng.graph.search_symbols(query, limit=1)
      if hits.is_empty() {
        return "{\"found\":false}"
      }
      let tree = slot.eng.graph.call_hierarchy(
        hits[0],
        Outgoing,
        max_depth=depth,
      )
      let out : @json.Json = {
        "found": @json.Json::boolean(true),
        "symbol": @json.Json::string(tree.symbol_name),
        "callees": @json.Json::number(tree.children.length().to_double()),
      }
      out.stringify()
    }
    None => "{\"found\":false}"
  }
}
