///|
fn inc_nested_count(
  tbl : Map[SymId, Map[SymId, Int32]],
  a : SymId,
  b : SymId,
  delta : Int32,
) -> Unit {
  if delta == 0 {
    return
  }
  match tbl.get(a) {
    Some(inner) => inner[b] = inner.get(b).unwrap_or(0) + delta
    None => {
      let inner : Map[SymId, Int32] = Map([])
      inner[b] = delta
      tbl[a] = inner
    }
  }
}

///|
fn dec_nested_count(
  tbl : Map[SymId, Map[SymId, Int32]],
  a : SymId,
  b : SymId,
  delta : Int32,
) -> Unit {
  if delta == 0 {
    return
  }
  if tbl.get(a) is Some(inner) {
    if inner.get(b) is Some(cur) {
      let nxt = cur - delta
      if nxt <= 0 {
        inner.remove(b)
      } else {
        inner[b] = nxt
      }
    }
    if inner.is_empty() {
      tbl.remove(a)
    }
  }
}

///|
/// Remove all 4 contribution tables for `fid` with zero-count key eviction.
pub fn SymbolGraph::remove_document_by_id(
  self : SymbolGraph,
  fid : FileId,
) -> Bool {
  if !self.active_files.contains(fid) {
    return false
  }
  self.active_files.remove(fid)

  if self.file_defs.get(fid) is Some(defs) {
    for d in defs {
      if self.sym_defs.get(d.sym) is Some(arr) {
        let kept = arr.filter(fn(item) { item.file != fid })
        if kept.is_empty() {
          self.sym_defs.remove(d.sym)
        } else {
          self.sym_defs[d.sym] = kept
        }
      }
    }
    self.file_defs.remove(fid)
  }

  if self.file_refs.get(fid) is Some(frefs) {
    for sym, _ in frefs {
      if self.sym_refs.get(sym) is Some(smap) {
        smap.remove(fid)
        if smap.is_empty() {
          self.sym_refs.remove(sym)
        }
      }
    }
    self.file_refs.remove(fid)
  }

  if self.file_call_contrib.get(fid) is Some(calls) {
    for entry in calls {
      let (caller, callee, delta) = entry
      dec_nested_count(self.call_out, caller, callee, delta)
      dec_nested_count(self.call_in, callee, caller, delta)
    }
    self.file_call_contrib.remove(fid)
  }

  if self.file_impl_contrib.get(fid) is Some(impls) {
    for ic in impls {
      dec_nested_count(
        self.impl_trait_to_impls,
        ic.target_trait,
        ic.implementor,
        1,
      )
      dec_nested_count(
        self.impl_impl_to_traits,
        ic.implementor,
        ic.target_trait,
        1,
      )
      if ic.is_reference {
        dec_nested_count(
          self.ref_equiv_edges,
          ic.implementor,
          ic.target_trait,
          1,
        )
        dec_nested_count(
          self.ref_equiv_edges,
          ic.target_trait,
          ic.implementor,
          1,
        )
      }
    }
    self.file_impl_contrib.remove(fid)
  }

  self.epoch += 1
  true
}

///|
pub fn SymbolGraph::remove_document(
  self : SymbolGraph,
  relative_path : String,
) -> Bool {
  match self.file_ids.get(relative_path) {
    Some(fid) => self.remove_document_by_id(fid)
    None => false
  }
}

///|
/// Atomically upsert a SCIP `Document`, preserving incremental equivalence.
pub fn SymbolGraph::upsert_document(
  self : SymbolGraph,
  doc : @scip_model.Document,
  confidence~ : EdgeConfidence = Exact,
) -> FileId {
  let fid = self.intern_file(
    doc.relative_path,
    doc.language,
    doc.position_encoding,
  )
  if self.active_files.contains(fid) {
    ignore(self.remove_document_by_id(fid))
  }
  self.active_files.insert(fid)

  let info_by_sym : Map[String, @scip_model.SymbolInfo] = Map([])
  let impl_contribs : Array[ImplContrib] = []
  for sinfo in doc.symbols {
    if sinfo.symbol.is_empty() || @scip_symbol.is_local_fast(sinfo.symbol) {
      continue
    }
    info_by_sym[sinfo.symbol] = sinfo
    let sid = self.intern_sym(sinfo.symbol)
    if sinfo.kind != 0 {
      self.sym_kinds[sid.0] = sinfo.kind
    }
    if !sinfo.display_name.is_empty() {
      self.sym_display_names[sid.0] = sinfo.display_name
    }
    for rel in sinfo.relationships {
      if rel.symbol.is_empty() || @scip_symbol.is_local_fast(rel.symbol) {
        continue
      }
      let target = self.intern_sym(rel.symbol)
      if rel.is_implementation {
        inc_nested_count(self.impl_trait_to_impls, target, sid, 1)
        inc_nested_count(self.impl_impl_to_traits, sid, target, 1)
        if rel.is_reference {
          inc_nested_count(self.ref_equiv_edges, sid, target, 1)
          inc_nested_count(self.ref_equiv_edges, target, sid, 1)
        }
        impl_contribs.push({
          implementor: sid,
          target_trait: target,
          is_reference: rel.is_reference,
        })
      }
    }
  }
  if !impl_contribs.is_empty() {
    self.file_impl_contrib[fid] = impl_contribs
  }

  let defs_for_file : Array[DefSpan] = []
  let refs_for_file : Map[SymId, RefAgg] = Map([])

  for occ in doc.occurrences {
    if occ.symbol.is_empty() || @scip_symbol.is_local_fast(occ.symbol) {
      continue
    }
    let sid = self.intern_sym(occ.symbol)
    if occ.symbol_roles.is_definition() {
      let info_opt = info_by_sym.get(occ.symbol)
      let display_name = match info_opt {
        Some(si) =>
          if si.display_name.is_empty() {
            self.sym_display_names[sid.0]
          } else {
            si.display_name
          }
        None => self.sym_display_names[sid.0]
      }
      let kind = match info_opt {
        Some(si) => if si.kind != 0 { si.kind } else { self.sym_kinds[sid.0] }
        None => self.sym_kinds[sid.0]
      }
      let documentation = match info_opt {
        Some(si) => si.documentation
        None => []
      }
      let signature_text = match info_opt {
        Some(si) =>
          match si.signature_documentation {
            Some(sig) => Some(sig.text)
            None => None
          }
        None => None
      }
      let def_span : DefSpan = {
        file: fid,
        sym: sid,
        ident_range: occ.range,
        enclosing_range: occ.enclosing_range.unwrap_or(occ.range),
        display_name,
        kind,
        is_test: occ.symbol_roles.has(@scip_model.ROLE_TEST),
        is_generated: occ.symbol_roles.has(@scip_model.ROLE_GENERATED),
        documentation,
        signature_text,
      }
      defs_for_file.push(def_span)
      match self.sym_defs.get(sid) {
        Some(arr) => arr.push(def_span)
        None => self.sym_defs[sid] = [def_span]
      }
    } else {
      match refs_for_file.get(sid) {
        Some(agg) => {
          agg.count += 1
          agg.role_mask = agg.role_mask | occ.symbol_roles.0
          agg.max_confidence = agg.max_confidence.max(confidence)
        }
        None =>
          refs_for_file[sid] = {
            count: 1,
            role_mask: occ.symbol_roles.0,
            max_confidence: confidence,
          }
      }
    }
  }

  if !defs_for_file.is_empty() {
    self.file_defs[fid] = defs_for_file
  }
  if !refs_for_file.is_empty() {
    self.file_refs[fid] = refs_for_file
    for sid, agg in refs_for_file {
      let copy_agg : RefAgg = {
        count: agg.count,
        role_mask: agg.role_mask,
        max_confidence: agg.max_confidence,
      }
      match self.sym_refs.get(sid) {
        Some(smap) => smap[fid] = copy_agg
        None => {
          let smap : Map[FileId, RefAgg] = Map([])
          smap[fid] = copy_agg
          self.sym_refs[sid] = smap
        }
      }
    }
  }

  let calls = derive_calls_for_doc(self, doc.occurrences)
  if !calls.is_empty() {
    self.file_call_contrib[fid] = calls
    for entry in calls {
      let (caller, callee, delta) = entry
      inc_nested_count(self.call_out, caller, callee, delta)
      inc_nested_count(self.call_in, callee, caller, delta)
    }
  }

  self.epoch += 1
  fid
}

///|
/// Return a deterministic canonical string snapshot of all graph topology for equivalence verification.
pub fn SymbolGraph::canonical_snapshot(self : SymbolGraph) -> String {
  let files : Array[String] = []
  for fid in self.active_files {
    files.push(self.file_path(fid))
  }
  files.sort()

  let defs : Array[String] = []
  for sid, arr in self.sym_defs {
    let sname = self.sym_name(sid)
    for d in arr {
      defs.push(
        sname +
        "@" +
        self.file_path(d.file) +
        ":" +
        d.ident_range.start_line.to_string(),
      )
    }
  }
  defs.sort()

  let refs : Array[String] = []
  for sid, smap in self.sym_refs {
    let sname = self.sym_name(sid)
    for fid, agg in smap {
      refs.push(
        self.file_path(fid) +
        "->" +
        sname +
        "=" +
        agg.count.to_string() +
        ":" +
        agg.role_mask.to_string(),
      )
    }
  }
  refs.sort()

  let calls : Array[String] = []
  for caller, targets in self.call_out {
    let cn = self.sym_name(caller)
    for callee, cnt in targets {
      calls.push(cn + "=>" + self.sym_name(callee) + "=" + cnt.to_string())
    }
  }
  calls.sort()

  let impls : Array[String] = []
  for tr, imps in self.impl_trait_to_impls {
    let tn = self.sym_name(tr)
    for imp, cnt in imps {
      impls.push(self.sym_name(imp) + " impl " + tn + "=" + cnt.to_string())
    }
  }
  impls.sort()

  [
    "F:" + files.join(","),
    "D:" + defs.join(","),
    "R:" + refs.join(","),
    "C:" + calls.join(","),
    "I:" + impls.join(","),
  ].join("\n")
}
