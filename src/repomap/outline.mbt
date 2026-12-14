///|
pub(all) struct OutlineNode {
  def_span : @graph.DefSpan
  parent : Int32?
  children : Array[Int32]
  sig_start : Int32
  sig_end : Int32
}

///|
fn cmp_def_for_outline(a : @graph.DefSpan, b : @graph.DefSpan) -> Int32 {
  let c1 = a.enclosing_range.start_line.compare(b.enclosing_range.start_line)
  if c1 != 0 {
    return c1
  }
  let c2 = a.enclosing_range.start_char.compare(b.enclosing_range.start_char)
  if c2 != 0 {
    return c2
  }
  let c3 = b.enclosing_range.end_line.compare(a.enclosing_range.end_line)
  if c3 != 0 {
    return c3
  }
  b.enclosing_range.end_char.compare(a.enclosing_range.end_char)
}

///|
/// Build containment forest for all `DefSpan`s inside one file.
pub fn build_outline_forest(
  defs : Array[@graph.DefSpan],
  line_index : @span.LineIndex?,
  max_sig_lines : Int32,
) -> Array[OutlineNode] {
  let sorted = defs.copy()
  sorted.sort_by(cmp_def_for_outline)
  let nodes : Array[OutlineNode] = []
  let stack : Array[Int32] = []
  for d in sorted {
    while !stack.is_empty() {
      let top_idx = stack[stack.length() - 1]
      if nodes[top_idx].def_span.enclosing_range.contains(d.enclosing_range) {
        break
      }
      ignore(stack.pop())
    }
    let parent = if stack.is_empty() {
      None
    } else {
      Some(stack[stack.length() - 1])
    }
    let (sig_start, sig_end) = extract_signature_lines(
      d, line_index, max_sig_lines,
    )
    let idx = nodes.length()
    nodes.push({ def_span: d, parent, children: [], sig_start, sig_end, })
    if parent is Some(p) {
      nodes[p].children.push(idx)
    }
    stack.push(idx)
  }
  nodes
}
