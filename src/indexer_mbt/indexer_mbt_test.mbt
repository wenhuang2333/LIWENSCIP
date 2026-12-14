///|
test "scip-liwen two-pass cross-package references, trait impls, and local type propagation" {
  let mod_src =
    #|name = "mini/app"
    #|version = "0.1.0"
    #|source = "src"
  let pkg_main =
    #|import {
    #|  "mini/app/core" @c,
    #|}
  let core_src =
    #|///|
    #|pub trait Hashable {
    #|  hash_val(Self) -> Int
    #|}
    #|
    #|///|
    #|pub struct Item {
    #|  id : Int
    #|}
    #|
    #|///|
    #|pub fn Item::new(id : Int) -> Item {
    #|  { id }
    #|}
    #|
    #|///|
    #|pub fn Item::compute(self : Item) -> Int {
    #|  self.id + 1
    #|}
    #|
    #|///|
    #|pub impl Hashable for Item with hash_val(self) {
    #|  self.id
    #|}
  let main_src =
    #|///|
    #|pub fn run() -> Int {
    #|  let item = @c.Item::new(7)
    #|  item.compute()
    #|}
  let input : @indexer_mbt.WorkspaceInput = {
    project_root_uri: "file:///mini",
    mod_manifest_name: "moon.mod",
    mod_manifest_content: mod_src,
    pkg_manifests: [
      { pkg_dir: "src/core", filename: "moon.pkg", content: "", },
      { pkg_dir: "src/main", filename: "moon.pkg", content: pkg_main, },
    ],
    external_mbtis: [],
    source_files: [
      {
        relative_path: "src/core/item.mbt",
        pkg_dir: "src/core",
        role: Normal,
        content: core_src,
      },
      {
        relative_path: "src/main/main.mbt",
        pkg_dir: "src/main",
        role: Normal,
        content: main_src,
      },
    ],
  }
  let (idx, warns) = @indexer_mbt.index_workspace(input)
  assert_eq(warns.length(), 0)
  assert_eq(idx.documents.length(), 2)

  // Check Trait implementation relationship on Item#hash_val(Hashable).
  let core_doc = idx.documents[0]
  let mut found_impl_rel = false
  for s in core_doc.symbols {
    for rel in s.relationships {
      if rel.is_implementation {
        found_impl_rel = true
      }
    }
  }
  assert_true(found_impl_rel)

  // Check cross-package @c.Item::new and local-type-propagated item.compute() in main.mbt!
  let main_doc = idx.documents[1]
  let mut saw_new_ref = false
  let mut saw_compute_ref = false
  let mut saw_local = false
  for occ in main_doc.occurrences {
    ignore(@scip_symbol.parse_symbol(occ.symbol))
    if occ.symbol.contains("core/Item#new().") &&
      occ.symbol_roles.is_reference() {
      saw_new_ref = true
    }
    if occ.symbol.contains("core/Item#compute().") &&
      occ.symbol_roles.is_reference() {
      saw_compute_ref = true
    }
    if @scip_symbol.is_local_fast(occ.symbol) {
      saw_local = true
    }
  }
  assert_true(saw_new_ref)
  assert_true(saw_compute_ref)
  assert_true(saw_local)
}
