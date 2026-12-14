///|
fn write_space_escaped(
  buf : StringBuilder,
  val : String,
  empty_as_dot : Bool,
) -> Unit {
  if val.is_empty() && empty_as_dot {
    buf.write_char('.')
    return
  }
  for ch in val {
    if ch == ' ' {
      buf.write_string("  ")
    } else {
      buf.write_char(ch)
    }
  }
}

///|
fn write_identifier(buf : StringBuilder, name : String) -> Unit {
  if is_simple_ident(name) {
    buf.write_string(name)
  } else {
    buf.write_char('`')
    for ch in name {
      if ch == '`' {
        buf.write_string("``")
      } else {
        buf.write_char(ch)
      }
    }
    buf.write_char('`')
  }
}

///|
/// Format a `ScipSymbol` back into its canonical SCIP string representation.
pub fn format_symbol(sym : ScipSymbol) -> String {
  match sym {
    Local(id) => "local " + id
    Global(g) => {
      let buf = StringBuilder()
      write_space_escaped(buf, g.scheme, false)
      buf.write_char(' ')
      write_space_escaped(buf, g.pkg.manager, true)
      buf.write_char(' ')
      write_space_escaped(buf, g.pkg.name, true)
      buf.write_char(' ')
      write_space_escaped(buf, g.pkg.version, true)
      buf.write_char(' ')
      for d in g.descriptors {
        match d.suffix {
          Namespace => {
            write_identifier(buf, d.name)
            buf.write_char('/')
          }
          Type => {
            write_identifier(buf, d.name)
            buf.write_char('#')
          }
          Term => {
            write_identifier(buf, d.name)
            buf.write_char('.')
          }
          Meta => {
            write_identifier(buf, d.name)
            buf.write_char(':')
          }
          Macro => {
            write_identifier(buf, d.name)
            buf.write_char('!')
          }
          Method => {
            write_identifier(buf, d.name)
            buf.write_char('(')
            buf.write_string(d.disambiguator)
            buf.write_string(").")
          }
          TypeParameter => {
            buf.write_char('[')
            write_identifier(buf, d.name)
            buf.write_char(']')
          }
          Parameter => {
            buf.write_char('(')
            write_identifier(buf, d.name)
            buf.write_char(')')
          }
        }
      }
      buf.to_string()
    }
  }
}
