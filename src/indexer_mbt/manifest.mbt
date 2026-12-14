///|
fn extract_string_from_json(
  obj : Map[String, @json.Json],
  key : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn extract_string_from_dsl(ast : @moon_config.Ast, field : String) -> String {
  for stmt in ast.0 {
    match stmt {
      @moon_config.Statement::Assign(f) =>
        if f.key == field {
          match f.value {
            @moon_config.Expr::String(str~, ..) => return str
            _ => ()
          }
        }
      _ => ()
    }
  }
  ""
}

///|
fn parse_dep_versions_dsl(ast : @moon_config.Ast) -> Map[String, String] {
  let deps : Map[String, String] = Map([])
  let stmts = @moon_config.find_statements(ast, "import")
  for stmt in stmts.0 {
    match stmt {
      @moon_config.Statement::Import(items~, ..) =>
        for item in items {
          match item.path.find("@") {
            Some(idx) => {
              let pkg = item.path.clamped_view(start=0, end=idx).to_owned()
              let ver = item.path
                .clamped_view(start=idx + 1, end=item.path.length())
                .to_owned()
              deps[pkg] = ver
            }
            None => deps[item.path] = "0.1.0"
          }
        }
      _ => ()
    }
  }
  deps
}

///|
/// Stage 1: Parse `moon.mod` or `moon.mod.json`.
pub fn load_module_meta(
  manifest_name : String,
  content : String,
  warnings : Array[String],
) -> (ModuleMeta, Map[String, String]) {
  if manifest_name.has_suffix(".json") {
    let parsed = @json.parse(content) catch {
      e => {
        warnings.push("Failed to parse " + manifest_name + ": " + e.to_string())
        return (
          { name: "unknown/mod", version: "0.1.0", source_root: "", },
          Map([]),
        )
      }
    }
    match parsed {
      Object(obj) => {
        let name = extract_string_from_json(obj, "name")
        let version = extract_string_from_json(obj, "version")
        let source_root = extract_string_from_json(obj, "source")
        let deps : Map[String, String] = Map([])
        if obj.get("deps") is Some(Object(dobj)) {
          for k, v in dobj {
            match v {
              String(ver) => deps[k] = ver
              _ => deps[k] = "0.1.0"
            }
          }
        }
        (
          {
            name: if name.is_empty() {
              "unknown/mod"
            } else {
              name
            },
            version: if version.is_empty() {
              "0.1.0"
            } else {
              version
            },
            source_root,
          },
          deps,
        )
      }
      _ =>
        ({ name: "unknown/mod", version: "0.1.0", source_root: "", }, Map([]))
    }
  } else {
    let res = @moon_config.parse_moon_mod(name=manifest_name, content)
    let name = extract_string_from_dsl(res.ast, "name")
    let version = extract_string_from_dsl(res.ast, "version")
    let source_root = extract_string_from_dsl(res.ast, "source")
    let deps = parse_dep_versions_dsl(res.ast)
    (
      {
        name: if name.is_empty() {
          "unknown/mod"
        } else {
          name
        },
        version: if version.is_empty() {
          "0.1.0"
        } else {
          version
        },
        source_root,
      },
      deps,
    )
  }
}

///|
pub fn default_pkg_alias(pkg_path : String) -> String {
  match pkg_path.rev_find("/") {
    Some(idx) =>
      pkg_path.clamped_view(start=idx + 1, end=pkg_path.length()).to_owned()
    None => pkg_path
  }
}

///|
pub fn compute_full_pkg_path(mod_meta : ModuleMeta, pkg_dir : String) -> String {
  if pkg_dir.is_empty() || pkg_dir == mod_meta.source_root {
    return mod_meta.name
  }
  let rel = if !mod_meta.source_root.is_empty() &&
    pkg_dir.has_prefix(mod_meta.source_root + "/") {
    let start = mod_meta.source_root.length() + 1
    pkg_dir.clamped_view(start~, end=pkg_dir.length()).to_owned()
  } else {
    pkg_dir
  }
  if rel.is_empty() {
    mod_meta.name
  } else {
    mod_meta.name + "/" + rel
  }
}

///|
fn parse_json_import_array(
  arr : Array[@json.Json],
  out : Map[String, String],
) -> Unit {
  for item in arr {
    match item {
      String(path) => out[default_pkg_alias(path)] = path
      Object(iobj) => {
        let path = extract_string_from_json(iobj, "path")
        let alias_ = extract_string_from_json(iobj, "alias")
        if !path.is_empty() {
          let key = if alias_.is_empty() {
            default_pkg_alias(path)
          } else {
            alias_
          }
          out[key] = path
        }
      }
      _ => ()
    }
  }
}

///|
pub fn parse_pkg_scope(
  mod_meta : ModuleMeta,
  manifest : PkgManifestInput,
  warnings : Array[String],
) -> PkgScopeInfo {
  let full_pkg_path = compute_full_pkg_path(mod_meta, manifest.pkg_dir)
  let normal_imports : Map[String, String] = Map([])
  let test_imports : Map[String, String] = Map([])
  let wbtest_imports : Map[String, String] = Map([])

  // Implicit self package alias for blackbox tests
  test_imports[default_pkg_alias(full_pkg_path)] = full_pkg_path

  if manifest.filename.has_suffix(".json") {
    let parsed = @json.parse(manifest.content) catch {
      e => {
        warnings.push(
          "Failed to parse " +
          manifest.pkg_dir +
          "/moon.pkg.json: " +
          e.to_string(),
        )
        return { full_pkg_path, normal_imports, test_imports, wbtest_imports, }
      }
    }
    if parsed is Object(obj) {
      if obj.get("import") is Some(Array(arr)) {
        parse_json_import_array(arr, normal_imports)
      }
      if obj.get("test-import") is Some(Array(arr)) {
        parse_json_import_array(arr, test_imports)
      }
      if obj.get("wbtest-import") is Some(Array(arr)) {
        parse_json_import_array(arr, wbtest_imports)
      }
    }
  } else {
    let res = @moon_config.parse_moon_pkg(
      name=manifest.filename,
      manifest.content,
    )
    let stmts = @moon_config.find_statements(res.ast, "import")
    for stmt in stmts.0 {
      if stmt is @moon_config.Statement::Import(items~, kind~, ..) {
        let target = match kind {
          Normal => normal_imports
          Test => test_imports
          Wbtest => wbtest_imports
        }
        for item in items {
          let key = match item.alias_ {
            Some((a, _)) => a
            None => default_pkg_alias(item.path)
          }
          target[key] = item.path
        }
      }
    }
  }
  // Whitebox tests inherit normal imports
  for k, v in normal_imports {
    if !wbtest_imports.contains(k) {
      wbtest_imports[k] = v
    }
  }
  { full_pkg_path, normal_imports, test_imports, wbtest_imports, }
}

///|
pub fn PkgScopeInfo::imports_for_role(
  self : PkgScopeInfo,
  role : FileRole,
) -> Map[String, String] {
  match role {
    Normal => self.normal_imports
    BlackboxTest => self.test_imports
    WhiteboxTest => self.wbtest_imports
  }
}
