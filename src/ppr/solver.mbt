///|
pub struct WarmStartCache {
  focus_fingerprint : String
  file_mass : Map[@graph.FileId, Double]
  sym_mass : Map[@graph.SymId, Double]
}

///|
pub fn build_teleport_vector(
  csr : CompiledCsr,
  graph : @graph.SymbolGraph,
  query : PprQuery,
) -> FixedArray[Double] {
  let n = csr.total_nodes
  if n == 0 {
    return FixedArray::make(0, 0.0)
  }
  let v = FixedArray::make(n, 0.0)
  let mut sum = 0.0
  for fid in query.focus_files {
    if csr.file_to_node.get(fid) is Some(idx) {
      v[idx] = v[idx] + 1.0
      sum += 1.0
    }
  }
  for sid in query.focus_symbols {
    if csr.sym_to_node.get(sid) is Some(idx) {
      v[idx] = v[idx] + 2.5
      sum += 2.5
    }
    for def_span in graph.find_definitions(sid) {
      if csr.file_to_node.get(def_span.file) is Some(fidx) {
        v[fidx] = v[fidx] + 0.5
        sum += 0.5
      }
    }
  }
  if sum <= 0.0 {
    let uniform = 1.0 / n.to_double()
    for i = 0; i < n; i = i + 1 {
      v[i] = uniform
    }
  } else {
    for i = 0; i < n; i = i + 1 {
      v[i] = v[i] / sum
    }
  }
  v
}

///|
pub fn build_init_vector(
  csr : CompiledCsr,
  teleport : FixedArray[Double],
  warm_opt : WarmStartCache?,
  fingerprint : String,
) -> FixedArray[Double] {
  let n = csr.total_nodes
  if n == 0 {
    return FixedArray::make(0, 0.0)
  }
  match warm_opt {
    Some(cache) if cache.focus_fingerprint == fingerprint => {
      let init = FixedArray::make(n, 0.0)
      let mut sum = 0.0
      for i = 0; i < csr.num_files; i = i + 1 {
        let m = cache.file_mass.get(csr.node_to_file[i]).unwrap_or(0.0)
        init[i] = m
        sum += m
      }
      for i = 0; i < csr.num_syms; i = i + 1 {
        let m = cache.sym_mass.get(csr.node_to_sym[i]).unwrap_or(0.0)
        let idx = csr.num_files + i
        init[idx] = m
        sum += m
      }
      if sum > 0.0 {
        for i = 0; i < n; i = i + 1 {
          init[i] = init[i] / sum
        }
        return init
      }
    }
    _ => ()
  }
  let init = FixedArray::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    init[i] = teleport[i]
  }
  init
}

///|
/// Push-based flat-CSR Personalized PageRank solver with dangling compensation & double buffering.
pub fn solve_power_iteration(
  csr : CompiledCsr,
  teleport : FixedArray[Double],
  init_pi : FixedArray[Double],
  alpha : Double,
  tolerance : Double,
  max_iters : Int32,
) -> (FixedArray[Double], Int32, Double) {
  let n = csr.total_nodes
  if n == 0 {
    return (FixedArray::make(0, 0.0), 0, 0.0)
  }
  let mut cur = init_pi
  let mut next = FixedArray::make(n, 0.0)
  let one_minus_alpha = 1.0 - alpha
  let mut iters = 0
  let mut last_diff = 0.0

  while iters < max_iters {
    let mut dangling_sum = 0.0
    for i = 0; i < csr.dangling_nodes.length(); i = i + 1 {
      dangling_sum += cur[csr.dangling_nodes[i]]
    }
    let teleport_coeff = one_minus_alpha + alpha * dangling_sum
    for i = 0; i < n; i = i + 1 {
      next[i] = teleport_coeff * teleport[i]
    }
    for src = 0; src < n; src = src + 1 {
      let mass = alpha * cur[src]
      if mass == 0.0 {
        continue
      }
      let start = csr.row_ptr[src]
      let end = csr.row_ptr[src + 1]
      for e = start; e < end; e = e + 1 {
        let dst = csr.col_idx[e]
        next[dst] = next[dst] + mass * csr.norm_weights[e]
      }
    }
    let mut l1 = 0.0
    for i = 0; i < n; i = i + 1 {
      let d = next[i] - cur[i]
      l1 += if d < 0.0 { -d } else { d }
    }
    iters += 1
    last_diff = l1
    let tmp = cur
    cur = next
    next = tmp
    if l1 < tolerance {
      break
    }
  }
  (cur, iters, last_diff)
}
