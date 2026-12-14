///|
fn parse_int_or(s : String, fallback : Int32) -> Int32 {
  @string.parse_int(s[:]) catch {
    _ => fallback
  }
}

///|
fn parse_csv_ints(csv : String) -> Array[Int32] {
  let out : Array[Int32] = []
  for part in csv.split(",") {
    let s = part.trim().to_owned()
    if !s.is_empty() {
      let v = parse_int_or(s, 0)
      if v > 0 {
        out.push(v)
      }
    }
  }
  if out.is_empty() {
    [2048, 4096, 8192]
  } else {
    out
  }
}

///|
fn parse_csv_strings(csv : String) -> Array[String] {
  let out : Array[String] = []
  for part in csv.split(",") {
    let s = part.trim().to_owned()
    if !s.is_empty() {
      out.push(s)
    }
  }
  out
}

///|
fn build_cli_command() -> @argparse.Command {
  @argparse.Command(
    "liwenscip",
    version="0.1.0",
    about="Pure MoonBit SCIP code intelligence kernel & denoised PPR RepoMap compiler",
    subcommands=[
      @argparse.Command(
        "index",
        about="Generate a standard .scip index for a workspace",
        flags=[
          @argparse.FlagArg(
            "embed-text",
            long="embed-text",
            about="Embed source text in Document.text",
          ),
          @argparse.FlagArg(
            "no-cache",
            long="no-cache",
            about="Disable incremental .liwenscip/cache.json",
          ),
        ],
        options=[
          @argparse.OptionArg(
            "root",
            long="root",
            default_values=["."],
            about="Workspace root directory",
          ),
          @argparse.OptionArg(
            "out",
            long="out",
            default_values=["index.scip"],
            about="Output .scip path",
          ),
          @argparse.OptionArg(
            "range-format",
            long="range-format",
            default_values=["dual"],
            about="dual|typed|legacy",
          ),
        ],
      ),
      @argparse.Command(
        "map",
        about="Compile a token-budgeted PPR RepoMap",
        flags=[
          @argparse.FlagArg(
            "exclude-focus",
            long="exclude-focus",
            about="Exclude focus files from RepoMap output",
          ),
          @argparse.FlagArg(
            "line-numbers",
            long="line-numbers",
            about="Include 1-based line numbers",
          ),
        ],
        options=[
          @argparse.OptionArg(
            "index",
            long="index",
            default_values=[""],
            about="Input .scip file",
          ),
          @argparse.OptionArg(
            "root",
            long="root",
            default_values=["."],
            about="Source root directory",
          ),
          @argparse.OptionArg(
            "focus",
            long="focus",
            action=Append,
            about="Focus file path",
          ),
          @argparse.OptionArg(
            "focus-symbol",
            long="focus-symbol",
            action=Append,
            about="Focus symbol query",
          ),
          @argparse.OptionArg(
            "budget",
            long="budget",
            default_values=["4096"],
            about="Max token budget",
          ),
          @argparse.OptionArg(
            "format",
            long="format",
            default_values=["text"],
            about="text|json",
          ),
        ],
      ),
      @argparse.Command(
        "refs",
        about="Query cross-file symbol definitions, references, and call hierarchy",
        options=[
          @argparse.OptionArg(
            "index",
            long="index",
            required=true,
            about="Input .scip file",
          ),
          @argparse.OptionArg(
            "symbol",
            long="symbol",
            required=true,
            about="Symbol query",
          ),
          @argparse.OptionArg(
            "mode",
            long="mode",
            default_values=["refs"],
            about="defs|refs|impls|callers|callees",
          ),
          @argparse.OptionArg(
            "depth",
            long="depth",
            default_values=["3"],
            about="Call hierarchy depth",
          ),
          @argparse.OptionArg(
            "limit",
            long="limit",
            default_values=["50"],
            about="Max results",
          ),
          @argparse.OptionArg(
            "format",
            long="format",
            default_values=["text"],
            about="text|json",
          ),
        ],
      ),
      @argparse.Command(
        "chunk",
        about="Emit AST/SCIP-aligned semantic code chunks",
        options=[
          @argparse.OptionArg(
            "index",
            long="index",
            required=true,
            about="Input .scip file",
          ),
          @argparse.OptionArg(
            "root",
            long="root",
            default_values=["."],
            about="Source root directory",
          ),
          @argparse.OptionArg(
            "max-tokens",
            long="max-tokens",
            default_values=["512"],
            about="Max chunk tokens",
          ),
          @argparse.OptionArg(
            "min-tokens",
            long="min-tokens",
            default_values=["128"],
            about="Min chunk merge threshold",
          ),
          @argparse.OptionArg(
            "overlap-lines",
            long="overlap-lines",
            default_values=["4"],
            about="Overlap lines on split",
          ),
          @argparse.OptionArg(
            "out",
            long="out",
            default_values=[""],
            about="Output JSONL file path",
          ),
        ],
      ),
      @argparse.Command(
        "inspect",
        about="Inspect and round-trip verify a .scip file",
        flags=[
          @argparse.FlagArg(
            "verify-roundtrip",
            long="verify-roundtrip",
            about="Verify decode -> encode -> decode equivalence",
          ),
        ],
        options=[
          @argparse.OptionArg(
            "index",
            long="index",
            required=true,
            about="Input .scip file",
          ),
          @argparse.OptionArg(
            "top",
            long="top",
            default_values=["15"],
            about="Top central files to show",
          ),
          @argparse.OptionArg(
            "format",
            long="format",
            default_values=["text"],
            about="text|json",
          ),
        ],
      ),
      @argparse.Command(
        "eval",
        about="Run offline Git Commit Recall@Budget benchmark",
        options=[
          @argparse.OptionArg(
            "repo",
            long="repo",
            default_values=["."],
            about="Target Git repository",
          ),
          @argparse.OptionArg(
            "index",
            long="index",
            default_values=[""],
            about="Optional prebuilt .scip index",
          ),
          @argparse.OptionArg(
            "commits",
            long="commits",
            default_values=["150"],
            about="Number of multi-file commits",
          ),
          @argparse.OptionArg(
            "budgets",
            long="budgets",
            default_values=["1024,2048,4096,8192"],
            about="Comma-separated budgets",
          ),
          @argparse.OptionArg(
            "baselines",
            long="baselines",
            default_values=["flat,bm25,raw_ppr,liwenscip_ppr"],
            about="Baselines",
          ),
          @argparse.OptionArg(
            "out",
            long="out",
            default_values=[""],
            about="Write report to file",
          ),
        ],
      ),
    ],
  )
}

///|
fn print_call_tree(node : @graph.CallTreeNode, indent : Int32) -> Unit {
  let pad = String::make(indent * 2, ' ')
  println(
    pad +
    "- " +
    node.symbol_name +
    " (calls=" +
    node.call_count.to_string() +
    ")",
  )
  for ch in node.children {
    print_call_tree(ch, indent + 1)
  }
}

///|
async fn main {
  let cmd = build_cli_command()
  let argv = @env.args()
  let slice : ArrayView[String] = if argv.length() > 1 { argv[1:] } else { [] }
  match cmd.parse_outcome(argv=slice) {
    Help(text) => println(text)
    Version(text) => println(text)
    Failed(err) => {
      println(err.to_string())
      @env.exit(2)
    }
    Parsed(matches) =>
      match matches.subcommand {
        Some(("index", sub)) => {
          let root = sub.values.get("root").unwrap_or(["."])[0]
          let out = sub.values.get("out").unwrap_or(["index.scip"])[0]
          let embed_text = sub.flags.get("embed-text").unwrap_or(false)
          let no_cache = sub.flags.get("no-cache").unwrap_or(false)
          let rf_str = sub.values.get("range-format").unwrap_or(["dual"])[0]
          let range_format : @scip_model.RangeEncodingMode = match rf_str {
            "typed" => Typed
            "legacy" => LegacyPacked
            _ => Dual
          }
          let input = scan_moonbit_workspace(root)
          let opts = {
            ..@indexer_mbt.IndexOptions::default(),
            embed_document_text: embed_text,
          }
          let (idx, _, hits, reindexed) = index_with_cache(
            root,
            input,
            opts,
            !no_cache,
          )
          let bytes = @scip_model.encode_index(idx, options={ range_format, })
          @fs.write_bytes_to_file(out, bytes) catch {
            e => {
              println("Write error: " + @debug.to_string(e))
              @env.exit(3)
            }
          }
          println(
            "Indexed " +
            idx.documents.length().to_string() +
            " documents (cached=" +
            hits.to_string() +
            ", parsed=" +
            reindexed.to_string() +
            ") -> " +
            out +
            " (" +
            bytes.length().to_string() +
            " bytes)",
          )
        }
        Some(("map", sub)) => {
          let index_path = sub.values.get("index").unwrap_or([""])[0]
          let root = sub.values.get("root").unwrap_or(["."])[0]
          let focus = sub.values.get("focus").unwrap_or([])
          let focus_syms = sub.values.get("focus-symbol").unwrap_or([])
          let budget = parse_int_or(
            sub.values.get("budget").unwrap_or(["4096"])[0],
            4096,
          )
          let exclude_focus = sub.flags.get("exclude-focus").unwrap_or(false)
          let line_numbers = sub.flags.get("line-numbers").unwrap_or(false)
          let fmt = sub.values.get("format").unwrap_or(["text"])[0]
          let eng = @engine.RepoEngine::new()
          if !index_path.is_empty() {
            ignore(load_scip_file(eng, index_path, source_root=root))
          } else {
            let input = scan_moonbit_workspace(root)
            let (idx, _, _, _) = index_with_cache(
              root,
              input,
              {
                ..@indexer_mbt.IndexOptions::default(),
                embed_document_text: true,
              },
              true,
            )
            ignore(eng.load_index(idx))
          }
          let res = eng.build_repomap(
            focus_files=focus,
            focus_symbols=focus_syms,
            ppr_config=@ppr.PprConfig::default(),
            map_config={
              ..@repomap.RepoMapConfig::default(),
              max_tokens: budget,
              exclude_focus_files: exclude_focus,
              show_line_numbers: line_numbers,
            },
          )
          if fmt == "json" {
            let files_j : Array[@json.Json] = []
            for p in res.selected_files {
              files_j.push(@json.Json::string(p))
            }
            let out_j : @json.Json = {
              "used_tokens": @json.Json::number(res.used_tokens.to_double()),
              "budget_tokens": @json.Json::number(res.budget_tokens.to_double()),
              "compression_ratio": @json.Json::number(res.compression_ratio),
              "selected_def_count": @json.Json::number(
                res.selected_def_count.to_double(),
              ),
              "selected_files": @json.Json::array(files_j),
              "content": @json.Json::string(res.content),
            }
            println(out_j.stringify())
          } else {
            println(res.content)
          }
        }
        Some(("refs", sub)) => {
          let index_path = sub.values.get("index").unwrap_or([""])[0]
          let query = sub.values.get("symbol").unwrap_or([""])[0]
          let mode = sub.values.get("mode").unwrap_or(["refs"])[0]
          let depth = parse_int_or(
            sub.values.get("depth").unwrap_or(["3"])[0],
            3,
          )
          let limit = parse_int_or(
            sub.values.get("limit").unwrap_or(["50"])[0],
            50,
          )
          let eng = @engine.RepoEngine::new()
          ignore(load_scip_file(eng, index_path))
          let hits = eng.graph.search_symbols(query, limit=5)
          if hits.is_empty() {
            println("No symbol matching: " + query)
            return
          }
          let sid = hits[0]
          match mode {
            "defs" =>
              for d in eng.graph.find_definitions(sid) {
                println(
                  eng.graph.file_path(d.file) +
                  ":" +
                  (d.ident_range.start_line + 1).to_string() +
                  " " +
                  d.display_name,
                )
              }
            "impls" =>
              for imp in eng.graph.find_implementations(sid) {
                println(eng.graph.sym_name(imp))
              }
            "callers" =>
              print_call_tree(
                eng.graph.call_hierarchy(sid, Incoming, max_depth=depth),
                0,
              )
            "callees" =>
              print_call_tree(
                eng.graph.call_hierarchy(sid, Outgoing, max_depth=depth),
                0,
              )
            _ => {
              let refs = eng.graph.find_references(sid)
              let mut shown = 0
              for pair in refs {
                if shown >= limit {
                  break
                }
                shown += 1
                println(
                  eng.graph.file_path(pair.0) +
                  " (count=" +
                  pair.1.count.to_string() +
                  ")",
                )
              }
            }
          }
        }
        Some(("chunk", sub)) => {
          let index_path = sub.values.get("index").unwrap_or([""])[0]
          let root = sub.values.get("root").unwrap_or(["."])[0]
          let max_tokens = parse_int_or(
            sub.values.get("max-tokens").unwrap_or(["512"])[0],
            512,
          )
          let min_tokens = parse_int_or(
            sub.values.get("min-tokens").unwrap_or(["128"])[0],
            128,
          )
          let overlap_lines = parse_int_or(
            sub.values.get("overlap-lines").unwrap_or(["4"])[0],
            4,
          )
          let out_path = sub.values.get("out").unwrap_or([""])[0]
          let eng = @engine.RepoEngine::new()
          ignore(load_scip_file(eng, index_path, source_root=root))
          let lines_out = StringBuilder()
          let cfg : @chunker.ChunkConfig = {
            ..@chunker.ChunkConfig::default(),
            max_chunk_tokens: max_tokens,
            min_chunk_tokens: min_tokens,
            overlap_lines,
          }
          for path in eng.file_paths() {
            for ch in eng.chunk_file(path, config=cfg) {
              let j : @json.Json = {
                "chunk_id": @json.Json::string(ch.chunk_id),
                "file_path": @json.Json::string(ch.file_path),
                "start_line": @json.Json::number(ch.start_line.to_double()),
                "end_line": @json.Json::number(ch.end_line.to_double()),
                "token_count": @json.Json::number(ch.token_count.to_double()),
                "content": @json.Json::string(ch.content),
              }
              lines_out.write_string(j.stringify())
              lines_out.write_char('\n')
            }
          }
          if out_path.is_empty() {
            println(lines_out.to_string())
          } else {
            @fs.write_string_to_file(out_path, lines_out.to_string()) catch {
              e => {
                println("Write error: " + @debug.to_string(e))
                @env.exit(3)
              }
            }
          }
        }
        Some(("inspect", sub)) => {
          let index_path = sub.values.get("index").unwrap_or([""])[0]
          let verify_rt = sub.flags.get("verify-roundtrip").unwrap_or(false)
          let raw = @fs.read_file_to_bytes(index_path) catch {
            e => {
              println("Read error: " + @debug.to_string(e))
              @env.exit(3)
            }
          }
          let idx = @scip_model.decode_index(raw) catch {
            e => {
              println("Decode error: " + Show::to_string(e))
              @env.exit(4)
            }
          }
          let mut occ_total = 0
          for d in idx.documents {
            occ_total += d.occurrences.length()
          }
          let mut rt_ok = true
          if verify_rt {
            let reencoded = @scip_model.encode_index(idx)
            let redecoded = @scip_model.decode_index(reencoded) catch {
              _ => {
                rt_ok = false
                idx
              }
            }
            if redecoded != idx {
              rt_ok = false
            }
          }
          let eng = @engine.RepoEngine::new()
          ignore(eng.load_index(idx))
          let stats = eng.stats()
          let json_out : @json.Json = {
            "documents": @json.Json::number(idx.documents.length().to_double()),
            "occurrences": @json.Json::number(occ_total.to_double()),
            "active_files": @json.Json::number(stats.active_files.to_double()),
            "defined_symbols": @json.Json::number(
              stats.defined_symbols.to_double(),
            ),
            "roundtrip_ok": @json.Json::boolean(rt_ok),
          }
          println(json_out.stringify())
          if verify_rt && !rt_ok {
            @env.exit(4)
          }
        }
        Some(("eval", sub)) => {
          let repo = sub.values.get("repo").unwrap_or(["."])[0]
          let index_path = sub.values.get("index").unwrap_or([""])[0]
          let commits = parse_int_or(
            sub.values.get("commits").unwrap_or(["150"])[0],
            150,
          )
          let budgets = parse_csv_ints(
            sub.values.get("budgets").unwrap_or(["1024,2048,4096,8192"])[0],
          )
          let baselines = parse_csv_strings(
            sub.values
            .get("baselines")
            .unwrap_or(["flat,bm25,raw_ppr,liwenscip_ppr"])[0],
          )
          let out_path = sub.values.get("out").unwrap_or([""])[0]
          let eng = @engine.RepoEngine::new()
          if !index_path.is_empty() {
            ignore(load_scip_file(eng, index_path, source_root=repo))
          } else {
            let input = scan_moonbit_workspace(repo)
            let (idx, _, _, _) = index_with_cache(
              repo,
              input,
              {
                ..@indexer_mbt.IndexOptions::default(),
                embed_document_text: true,
              },
              true,
            )
            ignore(eng.load_index(idx))
          }
          let (samples, qual_commits) = extract_git_eval_samples(
            repo, eng, commits,
          )
          let rows = @eval.run_ppr_eval(eng, samples, budgets, baselines~)
          let md = format_eval_markdown(
            repo,
            qual_commits,
            samples.length(),
            rows,
          )
          if out_path.is_empty() {
            println(md)
          } else {
            @fs.write_string_to_file(out_path, md) catch {
              e => {
                println("Write error: " + @debug.to_string(e))
                @env.exit(3)
              }
            }
          }
        }
        _ => println(cmd.render_help())
      }
  }
}
