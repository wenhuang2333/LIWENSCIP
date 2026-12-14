///|
pub struct CompiledCsr {
  epoch : Int32
  num_files : Int32
  num_syms : Int32
  total_nodes : Int32
  node_to_file : FixedArray[@graph.FileId]
  file_to_node : Map[@graph.FileId, Int32]
  node_to_sym : FixedArray[@graph.SymId]
  sym_to_node : Map[@graph.SymId, Int32]
  row_ptr : FixedArray[Int32]
  col_idx : FixedArray[Int32]
  norm_weights : FixedArray[Double]
  dangling_nodes : FixedArray[Int32]
}

///|
fn kind_weight(kind : Int32) -> Double {
  match kind {
    @scip_model.KIND_TRAIT
    | @scip_model.KIND_INTERFACE
    | @scip_model.KIND_PROTOCOL
    | @scip_model.KIND_STRUCT
    | @scip_model.KIND_CLASS
    | @scip_model.KIND_ENUM
    | @scip_model.KIND_TYPE_ALIAS
    | @scip_model.KIND_ERROR => 1.5
    @scip_model.KIND_FUNCTION
    | @scip_model.KIND_METHOD
    | @scip_model.KIND_TRAIT_METHOD
    | @scip_model.KIND_CONSTRUCTOR => 1.1
    @scip_model.KIND_FIELD
    | @scip_model.KIND_ENUM_MEMBER
    | @scip_model.KIND_CONSTANT
    | @scip_model.KIND_VARIABLE => 0.7
    _ => 1.0
  }
}

///|
fn role_weight(role_mask : Int32, focus_is_test : Bool) -> Double {
  if (role_mask & @scip_model.ROLE_GENERATED) != 0 {
    0.25
  } else if (role_mask & @scip_model.ROLE_TEST) != 0 && !focus_is_test {
    0.45
  } else if (role_mask & @scip_model.ROLE_IMPORT) != 0 {
    1.20
  } else {
    1.0
  }
}

///|
fn sym_idf(n_files : Int32, df : Int32, enable_idf : Bool) -> Double {
  if !enable_idf {
    return 1.0
  }
  let nf = n_files.to_double()
  let base = @math.ln(1.0 + nf / (1.0 + df.to_double()))
  if n_files >= 20 && df.to_double() > 0.5 * nf {
    0.5 * base
  } else {
    base
  }
}

///|
/// Compile a flat push-style CSR transition matrix from `SymbolGraph`.
pub fn compile_csr(
  graph : @graph.SymbolGraph,
  config : PprConfig,
  focus_is_test~ : Bool = false,
) -> CompiledCsr {
  let active_files = graph.active_file_ids()
  let defined_syms = graph.defined_sym_ids()
  let num_files = active_files.length()
  let num_syms = defined_syms.length()
  let total_nodes = num_files + num_syms

  let node_to_file = FixedArray::make(num_files, @graph.FileId(0))
  let file_to_node : Map[@graph.FileId, Int32] = Map([])
  for i = 0; i < num_files; i = i + 1 {
    let fid = active_files[i]
    node_to_file[i] = fid
    file_to_node[fid] = i
  }

  let node_to_sym = FixedArray::make(num_syms, @graph.SymId(0))
  let sym_to_node : Map[@graph.SymId, Int32] = Map([])
  for i = 0; i < num_syms; i = i + 1 {
    let sid = defined_syms[i]
    node_to_sym[i] = sid
    sym_to_node[sid] = num_files + i
  }

  let edges_src : Array[Int32] = []
  let edges_dst : Array[Int32] = []
  let edges_w : Array[Double] = []
  let out_sum = FixedArray::make(total_nodes, 0.0)
  let out_deg = FixedArray::make(total_nodes, 0)

  let push_edge = fn(u : Int32, v : Int32, w : Double) {
    if w <= 0.0 || u == v {
      return
    }
    edges_src.push(u)
    edges_dst.push(v)
    edges_w.push(w)
    out_sum[u] = out_sum[u] + w
    out_deg[u] = out_deg[u] + 1
  }

  // 1. File <-> Referenced Symbol edges (with IDF denoising)
  for f_idx = 0; f_idx < num_files; f_idx = f_idx + 1 {
    let fid = active_files[f_idx]
    let frefs = graph.file_ref_map(fid)
    for sid, agg in frefs {
      if sym_to_node.get(sid) is Some(s_node) {
        let df = graph.sym_doc_frequency(sid)
        let idf = sym_idf(num_files, df, config.enable_idf)
        let kw = if config.enable_idf {
          kind_weight(graph.sym_kind(sid))
        } else {
          1.0
        }
        let rw = role_weight(agg.role_mask, focus_is_test)
        let tf_term = 1.0 + @math.ln(1.0 + agg.count.to_double())
        let w = kw * agg.max_confidence.weight() * rw * tf_term * idf
        push_edge(f_idx, s_node, w)
        if config.gamma_rev > 0.0 {
          push_edge(s_node, f_idx, config.gamma_rev * w)
        }
      }
    }
  }

  // 2. Symbol <-> Defining File edges
  for s_idx = 0; s_idx < num_syms; s_idx = s_idx + 1 {
    let sid = defined_syms[s_idx]
    let s_node = num_files + s_idx
    let defs = graph.find_definitions(sid)
    let seen_files : Map[@graph.FileId, Bool] = Map([])
    for d in defs {
      seen_files[d.file] = true
    }
    let m_s = if seen_files.length() > 0 {
      seen_files.length().to_double()
    } else {
      1.0
    }
    for fid, _ in seen_files {
      if file_to_node.get(fid) is Some(f_node) {
        push_edge(s_node, f_node, config.beta_own / m_s)
        let fdef_cnt = graph.file_def_list(fid).length()
        let norm_contain = config.beta_contain /
          (if fdef_cnt > 1 { fdef_cnt.to_double().sqrt() } else { 1.0 })
        push_edge(f_node, s_node, norm_contain)
      }
    }
  }

  // 3. Call edges & Trait Implementation edges
  for s_idx = 0; s_idx < num_syms; s_idx = s_idx + 1 {
    let sid = defined_syms[s_idx]
    let s_node = num_files + s_idx
    let calls = graph.call_out_map(sid)
    for callee, cnt in calls {
      if sym_to_node.get(callee) is Some(c_node) {
        let idf = sym_idf(
          num_files,
          graph.sym_doc_frequency(callee),
          config.enable_idf,
        )
        let w = config.beta_call * (1.0 + @math.ln(1.0 + cnt.to_double())) * idf
        push_edge(s_node, c_node, w)
        if config.gamma_call_rev > 0.0 {
          push_edge(c_node, s_node, config.gamma_call_rev * w)
        }
      }
    }
    let imps = graph.trait_implementors(sid)
    for imp in imps {
      if sym_to_node.get(imp) is Some(i_node) {
        push_edge(i_node, s_node, config.beta_impl)
        push_edge(s_node, i_node, config.beta_impl)
      }
    }
  }

  // 4. Two-pass prefix sum into flat CSR arrays
  let row_ptr = FixedArray::make(total_nodes + 1, 0)
  for u = 0; u < total_nodes; u = u + 1 {
    row_ptr[u + 1] = row_ptr[u] + out_deg[u]
  }
  let total_edges = edges_src.length()
  let col_idx = FixedArray::make(total_edges, 0)
  let norm_weights = FixedArray::make(total_edges, 0.0)
  let write_pos = FixedArray::make(total_nodes, 0)
  for u = 0; u < total_nodes; u = u + 1 {
    write_pos[u] = row_ptr[u]
  }
  for i = 0; i < total_edges; i = i + 1 {
    let u = edges_src[i]
    let pos = write_pos[u]
    write_pos[u] = pos + 1
    col_idx[pos] = edges_dst[i]
    norm_weights[pos] = edges_w[i] / out_sum[u]
  }

  let dangling_list : Array[Int32] = []
  for u = 0; u < total_nodes; u = u + 1 {
    if out_deg[u] == 0 {
      dangling_list.push(u)
    }
  }
  let dangling_nodes = FixedArray::make(dangling_list.length(), 0)
  for i = 0; i < dangling_list.length(); i = i + 1 {
    dangling_nodes[i] = dangling_list[i]
  }

  {
    epoch: graph.epoch(),
    num_files,
    num_syms,
    total_nodes,
    node_to_file,
    file_to_node,
    node_to_sym,
    sym_to_node,
    row_ptr,
    col_idx,
    norm_weights,
    dangling_nodes,
  }
}
