///|
test "mcp workspace sandbox blocks path traversal and absolute escapes" {
  assert_true(
    validate_workspace_relative_path("/repo", "../../etc/passwd") is Err(_),
  )
  assert_true(validate_workspace_relative_path("/repo", "/etc/hosts") is Err(_))
  assert_true(
    validate_workspace_relative_path("/repo", "src/ppr/solver.mbt") is Ok(_),
  )
}
