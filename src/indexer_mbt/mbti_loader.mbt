///|
fn split_external_pkg(
  ctx : WorkspaceIndexContext,
  pkg_path : String,
) -> (String, String, Array[String]) {
  let parts : Array[String] = []
  for seg in pkg_path.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() {
      parts.push(s)
    }
  }
  if pkg_path == ctx.mod_meta.name ||
    pkg_path.has_prefix(ctx.mod_meta.name + "/") {
    let ns : Array[String] = []
    let prefix_parts = ctx.mod_meta.name.split("/").collect().length()
    for i = prefix_parts; i < parts.length(); i = i + 1 {
      ns.push(parts[i])
    }
    if ns.is_empty() {
      ns.push(default_pkg_alias(ctx.mod_meta.name))
    }
    return (ctx.mod_meta.name, ctx.mod_meta.version, ns)
  }
  // Match longest known dependency module name
  let mut best_mod = ""
  for dep, _ in ctx.dep_versions {
    if (pkg_path == dep || pkg_path.has_prefix(dep + "/")) &&
      dep.length() > best_mod.length() {
      best_mod = dep
    }
  }
  if !best_mod.is_empty() {
    let ver = ctx.dep_versions.get(best_mod).unwrap_or("0.1.0")
    let mod_seg_cnt = best_mod.split("/").collect().length()
    let ns : Array[String] = []
    for i = mod_seg_cnt; i < parts.length(); i = i + 1 {
      ns.push(parts[i])
    }
    if ns.is_empty() {
      ns.push(default_pkg_alias(best_mod))
    }
    return (best_mod, ver, ns)
  }
  if parts.length() >= 2 {
    let mod_name = parts[0] + "/" + parts[1]
    let ns : Array[String] = []
    for i = 2; i < parts.length(); i = i + 1 {
      ns.push(parts[i])
    }
    if ns.is_empty() {
      ns.push(parts[1])
    }
    (mod_name, "0.1.0", ns)
  } else {
    (pkg_path, "0.1.0", [pkg_path])
  }
}

///|
pub fn format_pkg_symbol(
  ctx : WorkspaceIndexContext,
  pkg_path : String,
  leaf_descs : Array[@scip_symbol.Descriptor],
) -> String {
  let (mod_name, version, ns_parts) = split_external_pkg(ctx, pkg_path)
  let descriptors : Array[@scip_symbol.Descriptor] = []
  for ns in ns_parts {
    descriptors.push({ name: ns, disambiguator: "", suffix: Namespace, })
  }
  for d in leaf_descs {
    descriptors.push(d)
  }
  @scip_symbol.format_symbol(
    Global({
      scheme: "scip-liwen",
      pkg: { manager: "mooncakes", name: mod_name, version, },
      descriptors,
    }),
  )
}

///|
pub fn register_export(
  ctx : WorkspaceIndexContext,
  pkg_path : String,
  name : String,
  sym : String,
) -> Unit {
  match ctx.pkg_exports.get(pkg_path) {
    Some(m) => m[name] = sym
    None => {
      let m : Map[String, String] = Map([])
      m[name] = sym
      ctx.pkg_exports[pkg_path] = m
    }
  }
}

///|
pub fn register_method(
  ctx : WorkspaceIndexContext,
  pkg_path : String,
  type_name : String,
  method_name : String,
  sym : String,
) -> Unit {
  let by_type = match ctx.pkg_methods.get(pkg_path) {
    Some(m) => m
    None => {
      let m : Map[String, Map[String, String]] = Map([])
      ctx.pkg_methods[pkg_path] = m
      m
    }
  }
  let by_method = match by_type.get(type_name) {
    Some(m) => m
    None => {
      let m : Map[String, String] = Map([])
      by_type[type_name] = m
      m
    }
  }
  by_method[method_name] = sym
  match ctx.method_by_name.get(method_name) {
    Some(arr) => arr.push((pkg_path, type_name, sym))
    None => ctx.method_by_name[method_name] = [(pkg_path, type_name, sym)]
  }
}

///|
pub fn register_ret_type(
  ctx : WorkspaceIndexContext,
  pkg_path : String,
  fn_key : String,
  ret_ty_key : String,
) -> Unit {
  if ret_ty_key.is_empty() {
    return
  }
  match ctx.pkg_ret_types.get(pkg_path) {
    Some(m) => m[fn_key] = ret_ty_key
    None => {
      let m : Map[String, String] = Map([])
      m[fn_key] = ret_ty_key
      ctx.pkg_ret_types[pkg_path] = m
    }
  }
}

///|
pub fn type_to_key(
  ctx : WorkspaceIndexContext,
  pkg_dir : String,
  role : FileRole,
  ty : @syntax.Type,
) -> String {
  match ty {
    Name(constr_id~, ..) =>
      match constr_id.id {
        Ident(name~) => {
          let scope = ctx.pkg_scopes.get(pkg_dir)
          let cur_pkg = match scope {
            Some(s) => s.full_pkg_path
            None => compute_full_pkg_path(ctx.mod_meta, pkg_dir)
          }
          cur_pkg + "::" + name
        }
        Dot(pkg~, id~) =>
          match ctx.pkg_scopes.get(pkg_dir) {
            Some(s) =>
              match s.imports_for_role(role).get(pkg) {
                Some(target_pkg) => target_pkg + "::" + id
                None => pkg + "::" + id
              }
            None => pkg + "::" + id
          }
      }
    _ => ""
  }
}

///|
fn mbti_type_to_key(pkg_path : String, ty : @syntax.Type) -> String {
  match ty {
    Name(constr_id~, ..) =>
      match constr_id.id {
        Ident(name~) => pkg_path + "::" + name
        Dot(pkg~, id~) => pkg + "::" + id
      }
    _ => ""
  }
}

///|
/// Stage 2: Load `.mbti` public contract files into the workspace symbol context.
pub fn ingest_mbtis(
  ctx : WorkspaceIndexContext,
  mbtis : Array[MbtiFileInput],
) -> Unit {
  for m in mbtis {
    if !m.version.is_empty() && !ctx.dep_versions.contains(m.pkg_path) {
      let (mod_name, _, _) = split_external_pkg(ctx, m.pkg_path)
      if !ctx.dep_versions.contains(mod_name) {
        ctx.dep_versions[mod_name] = m.version
      }
    }
    let (mbti, reports) = @mbti_parser.parse_string(m.content, name=m.pkg_path)
    if !reports.is_empty() {
      ctx.warnings.push("mbti parse diagnostics in " + m.pkg_path)
    }
    let eff_pkg = if mbti.package_name.is_empty() {
      m.pkg_path
    } else {
      mbti.package_name
    }
    for pair in mbti.sigs {
      let (sig, _) = pair
      match sig {
        @mbti_ast.Sig::Func(fs) => {
          let ret_key = mbti_type_to_key(eff_pkg, fs.return_.0)
          match fs.type_name {
            Some(tn) => {
              let ty_name = match tn.name {
                Ident(name~) => name
                Dot(pkg=_, id~) => id
              }
              let sym = format_pkg_symbol(ctx, eff_pkg, [
                { name: ty_name, disambiguator: "", suffix: Type, },
                { name: fs.name.name, disambiguator: "", suffix: Method, },
              ])
              register_method(ctx, eff_pkg, ty_name, fs.name.name, sym)
              register_ret_type(
                ctx,
                eff_pkg,
                ty_name + "::" + fs.name.name,
                ret_key,
              )
            }
            None => {
              let sym = format_pkg_symbol(ctx, eff_pkg, [
                { name: fs.name.name, disambiguator: "", suffix: Method, },
              ])
              register_export(ctx, eff_pkg, fs.name.name, sym)
              register_ret_type(ctx, eff_pkg, fs.name.name, ret_key)
            }
          }
        }
        @mbti_ast.Sig::Type(ts) => {
          let sym = format_pkg_symbol(ctx, eff_pkg, [
            { name: ts.name.name, disambiguator: "", suffix: Type, },
          ])
          register_export(ctx, eff_pkg, ts.name.name, sym)
        }
        @mbti_ast.Sig::Trait(trs) => {
          let sym = format_pkg_symbol(ctx, eff_pkg, [
            { name: trs.name.name, disambiguator: "", suffix: Type, },
          ])
          register_export(ctx, eff_pkg, trs.name.name, sym)
        }
        @mbti_ast.Sig::Const(cs) => {
          let sym = format_pkg_symbol(ctx, eff_pkg, [
            { name: cs.name.name, disambiguator: "", suffix: Term, },
          ])
          register_export(ctx, eff_pkg, cs.name.name, sym)
        }
        @mbti_ast.Sig::Alias(TypeAlias(name~, ..)) => {
          let sym = format_pkg_symbol(ctx, eff_pkg, [
            { name: name.name, disambiguator: "", suffix: Type, },
          ])
          register_export(ctx, eff_pkg, name.name, sym)
        }
        _ => ()
      }
    }
  }
}
