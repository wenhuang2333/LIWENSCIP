///|
/// Extract balanced multi-line signature header line bounds [sig_start, sig_end] (0-indexed).
pub fn extract_signature_lines(
  def_span : @graph.DefSpan,
  line_index : @span.LineIndex?,
  max_sig_lines : Int32,
) -> (Int32, Int32) {
  let start = def_span.ident_range.start_line
  match line_index {
    None => (start, start)
    Some(li) => {
      let total = li.line_count()
      if total == 0 || start < 0 || start >= total {
        return (start, start)
      }
      let enc_end = def_span.enclosing_range.end_line
      let limit_line = {
        let m1 = if enc_end < total { enc_end } else { total - 1 }
        let m2 = start + (if max_sig_lines > 0 { max_sig_lines - 1 } else { 0 })
        if m1 < m2 {
          m1
        } else {
          m2
        }
      }
      let mut paren = 0
      let mut bracket = 0
      for l = start; l <= limit_line; l = l + 1 {
        let text = li.line_text(l)
        for ch in text {
          if ch == '(' {
            paren += 1
          } else if ch == ')' && paren > 0 {
            paren -= 1
          } else if ch == '[' {
            bracket += 1
          } else if ch == ']' && bracket > 0 {
            bracket -= 1
          } else if ch == '{' && paren == 0 && bracket == 0 {
            return (start, l)
          }
        }
      }
      (start, limit_line)
    }
  }
}

///|
fn kind_keyword(kind : Int32) -> String {
  match kind {
    @scip_model.KIND_STRUCT => "struct"
    @scip_model.KIND_CLASS => "class"
    @scip_model.KIND_ENUM => "enum"
    @scip_model.KIND_TRAIT => "trait"
    @scip_model.KIND_INTERFACE => "interface"
    @scip_model.KIND_PROTOCOL => "protocol"
    @scip_model.KIND_ERROR => "suberror"
    @scip_model.KIND_TYPE | @scip_model.KIND_TYPE_ALIAS => "type"
    @scip_model.KIND_FUNCTION => "fn"
    @scip_model.KIND_METHOD
    | @scip_model.KIND_TRAIT_METHOD
    | @scip_model.KIND_CONSTRUCTOR => "fn"
    @scip_model.KIND_CONSTANT => "const"
    @scip_model.KIND_FIELD => "field"
    @scip_model.KIND_ENUM_MEMBER => "case"
    _ => ""
  }
}

///|
/// Synthesize a fallback signature line when source text is absent (Mode 2 & Mode 3).
pub fn synthesize_signature(def_span : @graph.DefSpan) -> String {
  match def_span.signature_text {
    Some(sig) if !sig.is_empty() => sig
    _ => {
      let kw = kind_keyword(def_span.kind)
      if kw.is_empty() {
        def_span.display_name
      } else {
        kw + " " + def_span.display_name
      }
    }
  }
}
