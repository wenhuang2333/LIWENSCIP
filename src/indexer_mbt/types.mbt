///|
#derive(Eq, @debug.Debug)
pub(all) enum FileRole {
  Normal
  BlackboxTest
  WhiteboxTest
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SourceFileInput {
  relative_path : String
  pkg_dir : String
  role : FileRole
  content : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct PkgManifestInput {
  pkg_dir : String
  filename : String
  content : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct MbtiFileInput {
  pkg_path : String
  version : String
  content : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct WorkspaceInput {
  project_root_uri : String
  mod_manifest_name : String
  mod_manifest_content : String
  pkg_manifests : Array[PkgManifestInput]
  external_mbtis : Array[MbtiFileInput]
  source_files : Array[SourceFileInput]
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct IndexOptions {
  emit_local_symbols : Bool
  embed_document_text : Bool
  max_ambiguous_candidates : Int32
}

///|
pub fn IndexOptions::default() -> IndexOptions {
  {
    emit_local_symbols: true,
    embed_document_text: false,
    max_ambiguous_candidates: 2,
  }
}

///|
pub(all) struct ModuleMeta {
  name : String
  version : String
  source_root : String
}

///|
pub(all) struct PkgScopeInfo {
  full_pkg_path : String
  normal_imports : Map[String, String]
  test_imports : Map[String, String]
  wbtest_imports : Map[String, String]
}

///|
pub struct WorkspaceIndexContext {
  mod_meta : ModuleMeta
  dep_versions : Map[String, String]
  pkg_scopes : Map[String, PkgScopeInfo]
  pkg_exports : Map[String, Map[String, String]]
  pkg_ret_types : Map[String, Map[String, String]]
  pkg_methods : Map[String, Map[String, Map[String, String]]]
  method_by_name : Map[String, Array[(String, String, String)]]
  using_aliases : Map[String, Map[String, String]]
  warnings : Array[String]
}
