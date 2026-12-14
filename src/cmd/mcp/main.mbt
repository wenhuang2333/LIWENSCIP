///|
fn parse_mcp_cli_args() -> (String, String, String, Int32) {
  let args = @env.args()
  let mut root = "."
  let mut index_path = ""
  let mut transport = "stdio"
  let mut port = 8765
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i += 2
    } else if a == "--index" && i + 1 < args.length() {
      index_path = args[i + 1]
      i += 2
    } else if a == "--transport" && i + 1 < args.length() {
      transport = args[i + 1]
      i += 2
    } else if a == "--port" && i + 1 < args.length() {
      port = @string.parse_int(args[i + 1][:]) catch { _ => 8765 }
      i += 2
    } else {
      i += 1
    }
  }
  (root, index_path, transport, port)
}

///|
async fn main {
  let (workspace_root, index_path, transport, port) = parse_mcp_cli_args()
  let (eng, idx_ctx, file_pkg_map) = init_workspace_engine(
    workspace_root, index_path,
  )

  let server = @server.MCPServer::MCPServer("liwenscip-mcp", "0.1.0")
    .with_title("liwenscip Code Intelligence MCP Server")
    .tool(
      "repo_map",
      "Compile a token-budgeted PPR RepoMap for focus files or symbols",
      (
        {
          "type": "object",
          "properties": {
            "focus_files": { "type": "array", "items": { "type": "string" } },
            "focus_symbols": { "type": "array", "items": { "type": "string" } },
            "max_tokens": { "type": "integer" },
            "exclude_focus_files": { "type": "boolean" },
            "show_line_numbers": { "type": "boolean" },
          },
        } : @json.Json),
      fn(_ctx, args) { Ok(handle_repo_map(eng, args)) },
    )
    .tool(
      "find_symbol_refs",
      "Find cross-file definitions and references for a symbol query",
      (
        {
          "type": "object",
          "properties": {
            "symbol_query": { "type": "string" },
            "include_related_impls": { "type": "boolean" },
            "limit": { "type": "integer" },
          },
          "required": ["symbol_query"],
        } : @json.Json),
      fn(_ctx, args) { Ok(handle_find_symbol_refs(eng, args)) },
    )
    .tool(
      "call_hierarchy",
      "Query cross-file incoming or outgoing call hierarchy for a symbol",
      (
        {
          "type": "object",
          "properties": {
            "symbol_query": { "type": "string" },
            "direction": { "type": "string" },
            "depth": { "type": "integer" },
            "max_nodes": { "type": "integer" },
          },
          "required": ["symbol_query", "direction"],
        } : @json.Json),
      fn(_ctx, args) { Ok(handle_call_hierarchy(eng, args)) },
    )
    .tool(
      "symbol_outline",
      "Return AST/SCIP symbol outline for a single workspace file",
      (
        {
          "type": "object",
          "properties": { "relative_path": { "type": "string" } },
          "required": ["relative_path"],
        } : @json.Json),
      fn(_ctx, args) { Ok(handle_symbol_outline(workspace_root, eng, args)) },
    )
    .tool(
      "notify_file_changed",
      "Trigger single-file incremental re-index inside workspace sandbox",
      (
        {
          "type": "object",
          "properties": { "relative_path": { "type": "string" } },
          "required": ["relative_path"],
        } : @json.Json),
      fn(_ctx, args) {
        Ok(
          handle_notify_file_changed(
            workspace_root, eng, idx_ctx, file_pkg_map, args,
          ),
        )
      },
    )
    .tool(
      "index_status",
      "Return current RepoEngine epoch, file count, symbol count, and tokenizer",
      ({ "type": "object", "properties": {} } : @json.Json),
      fn(_ctx, _args) { Ok(handle_index_status(workspace_root, eng)) },
    )
    .resource(
      "scip://workspace/stats",
      "Workspace Stats",
      "Current RepoEngine index statistics",
      "application/json",
      fn(_ctx) {
        let st = eng.stats()
        let j : @json.Json = {
          "epoch": @json.Json::number(st.epoch.to_double()),
          "active_files": @json.Json::number(st.active_files.to_double()),
          "defined_symbols": @json.Json::number(st.defined_symbols.to_double()),
          "tokenizer": @json.Json::string(st.tokenizer),
        }
        Ok(
          @types.ResourceReadResult::text(
            j.stringify(),
            uri="scip://workspace/stats",
            mime_type="application/json",
          ),
        )
      },
    )
    .resource(
      "scip://workspace/files",
      "Workspace Files",
      "List of indexed relative file paths",
      "application/json",
      fn(_ctx) {
        let arr : Array[@json.Json] = []
        for p in eng.file_paths() {
          arr.push(@json.Json::string(p))
        }
        let j : @json.Json = @json.Json::array(arr)
        Ok(
          @types.ResourceReadResult::text(
            j.stringify(),
            uri="scip://workspace/files",
            mime_type="application/json",
          ),
        )
      },
    )
    .prompt(
      "task_context_pack",
      "Generate a focused RepoMap context pack prompt for a coding task",
      [
        @types.PromptArgument::new(
          "focus_files",
          description="Comma-separated focus file paths",
          required=true,
        ),
      ],
      fn(_ctx, args) {
        let raw_files = extract_string_arg(args, "focus_files").unwrap_or("")
        let focus : Array[String] = []
        for part in raw_files.split(",") {
          let s = part.trim().to_owned()
          if !s.is_empty() {
            focus.push(s)
          }
        }
        let map = eng.build_repomap(focus_files=focus)
        let txt = "Relevant repository outline (tokens=" +
          map.used_tokens.to_string() +
          "):\n\n" +
          map.content
        Ok(
          @types.GetPromptResult::new([
            @types.PromptMessage::new(User, @types.ContentBlock::text(txt)),
          ]),
        )
      },
    )

  if transport == "http" {
    server.run_http(port~, path="/mcp")
  } else {
    server.run_stdio()
  }
}
