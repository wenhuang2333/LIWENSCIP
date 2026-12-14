///|
/// Validate that a caller-supplied relative path cannot escape the workspace root.
pub fn validate_workspace_relative_path(
  workspace_root : String,
  rel_path : String,
) -> Result[String, String] {
  if rel_path.is_empty() || rel_path.contains("\u0000") {
    return Err("Invalid empty or NUL path")
  }
  if rel_path.has_prefix("/") || rel_path.has_prefix("\\") {
    return Err("Absolute path is forbidden inside workspace sandbox")
  }
  // Reject Windows drive prefix like C:
  if rel_path.length() >= 2 && rel_path.at(1).to_int() == 0x3A {
    return Err("Drive-prefixed path is forbidden")
  }
  for seg in rel_path.split("/") {
    let s = seg.to_owned()
    if s == ".." {
      return Err("Path traversal '..' is forbidden")
    }
  }
  for seg in rel_path.split("\\") {
    let s = seg.to_owned()
    if s == ".." {
      return Err("Path traversal '..' is forbidden")
    }
  }
  let joined = @path.Path(workspace_root)
    .join(@path.Path(rel_path))
    .normalize()
    .to_string()
  Ok(joined)
}
