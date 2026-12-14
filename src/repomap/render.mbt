///|
/// Render selected definitions grouped by file with Mode 1/2/3 fallback and ancestor illumination.
pub fn render_selected_defs(
  graph : @graph.SymbolGraph,
  line_indexes : Map[String, @span.LineIndex],
  selected : Array[@ppr.RankedDef],
  show_line_numbers : Bool,
  max_sig_lines : Int32,
) -> (String, Array[String]) {
  if selected.is_empty() {
    return ("", [])
  }
  let by_file : Map[@graph.FileId, Array[@graph.DefSpan]] = Map([])
  let file_order : Array[@graph.FileId] = []
  for item in selected {
    let fid = item.def_span.file
    match by_file.get(fid) {
      Some(arr) => arr.push(item.def_span)
      None => {
        by_file[fid] = [item.def_span]
        file_order.push(fid)
      }
    }
  }

  let buf = StringBuilder()
  let used_paths : Array[String] = []
  for fid in file_order {
    let path = graph.file_path(fid)
    used_paths.push(path)
    buf.write_string(path)
    buf.write_string(":\n")

    let chosen = by_file.get(fid).unwrap_or([])
    match line_indexes.get(path) {
      Some(li) if li.line_count() > 0 => {
        let all_defs = graph.file_def_list(fid)
        let forest = build_outline_forest(all_defs, Some(li), max_sig_lines)
        let n_lines = li.line_count()
        let lit = FixedArray::make(n_lines, false)

        // Map (start_line, start_char) -> node index for ancestor illumination
        let chosen_keys : Map[(Int32, Int32), Bool] = Map([])
        for d in chosen {
          chosen_keys[(d.ident_range.start_line, d.ident_range.start_char)] = true
        }
        for i = 0; i < forest.length(); i = i + 1 {
          let d = forest[i].def_span
          if chosen_keys.contains(
              (d.ident_range.start_line, d.ident_range.start_char),
            ) {
            let mut cur : Int32? = Some(i)
            while cur is Some(idx) {
              let node = forest[idx]
              for l = node.sig_start
                  l <= node.sig_end && l < n_lines
                  l = l + 1 {
                if l >= 0 {
                  lit[l] = true
                }
              }
              cur = node.parent
            }
          }
        }
        // Fallback if a chosen def wasn't matched in forest
        for d in chosen {
          let l = d.ident_range.start_line
          if l >= 0 && l < n_lines {
            lit[l] = true
          }
        }
        // Smooth 1-line gaps
        for l = 1; l < n_lines - 1; l = l + 1 {
          if !lit[l] && lit[l - 1] && lit[l + 1] {
            lit[l] = true
          }
        }
        let mut prev_lit = -1
        for l = 0; l < n_lines; l = l + 1 {
          if lit[l] {
            if prev_lit == -1 && l > 0 {
              buf.write_string("⋮\n")
            } else if prev_lit != -1 && l > prev_lit + 1 {
              buf.write_string("⋮\n")
            }
            buf.write_string("│")
            if show_line_numbers {
              buf.write_string((l + 1).to_string())
              buf.write_string(": ")
            }
            buf.write_string(li.line_text(l))
            buf.write_char('\n')
            prev_lit = l
          }
        }
        if prev_lit != -1 && prev_lit < n_lines - 1 {
          buf.write_string("⋮\n")
        }
      }
      _ =>
        for d in chosen {
          buf.write_string("│")
          if show_line_numbers {
            buf.write_string((d.ident_range.start_line + 1).to_string())
            buf.write_string(": ")
          }
          buf.write_string(synthesize_signature(d))
          buf.write_char('\n')
        }
    }
    buf.write_char('\n')
  }
  (buf.to_string(), used_paths)
}
