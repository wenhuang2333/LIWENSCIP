///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '+' ||
  ch == '-' ||
  ch == '$'
}

///|
fn is_simple_ident(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  for ch in s {
    if !is_ident_char(ch) {
      return false
    }
  }
  true
}

///|
fn read_space_escaped_field(
  chars : Array[Char],
  pos : Ref[Int32],
  field_name : String,
) -> String raise SymbolParseError {
  let start = pos.val
  if start >= chars.length() {
    raise MissingHeaderField(field=field_name, offset=start)
  }
  let buf = StringBuilder()
  while pos.val < chars.length() {
    let ch = chars[pos.val]
    if ch == ' ' {
      if pos.val + 1 < chars.length() && chars[pos.val + 1] == ' ' {
        buf.write_char(' ')
        pos.val += 2
      } else {
        pos.val += 1
        let val = buf.to_string()
        if val.is_empty() {
          raise MissingHeaderField(field=field_name, offset=start)
        }
        return val
      }
    } else {
      buf.write_char(ch)
      pos.val += 1
    }
  }
  raise MissingHeaderField(field=field_name, offset=start)
}

///|
fn read_simple_ident(chars : Array[Char], pos : Ref[Int32]) -> String {
  let buf = StringBuilder()
  while pos.val < chars.length() && is_ident_char(chars[pos.val]) {
    buf.write_char(chars[pos.val])
    pos.val += 1
  }
  buf.to_string()
}

///|
fn read_identifier(
  chars : Array[Char],
  pos : Ref[Int32],
) -> String raise SymbolParseError {
  if pos.val >= chars.length() {
    raise UnexpectedChar(
      expected="<identifier>",
      actual="<eof>",
      offset=pos.val,
    )
  }
  if chars[pos.val] == '`' {
    let start = pos.val
    pos.val += 1
    let buf = StringBuilder()
    while pos.val < chars.length() {
      let ch = chars[pos.val]
      if ch == '`' {
        if pos.val + 1 < chars.length() && chars[pos.val + 1] == '`' {
          buf.write_char('`')
          pos.val += 2
        } else {
          pos.val += 1
          let val = buf.to_string()
          if val.is_empty() {
            raise UnterminatedEscape(offset=start)
          }
          return val
        }
      } else {
        buf.write_char(ch)
        pos.val += 1
      }
    }
    raise UnterminatedEscape(offset=start)
  } else {
    let id = read_simple_ident(chars, pos)
    if id.is_empty() {
      raise UnexpectedChar(
        expected="<identifier>",
        actual=chars[pos.val].to_string(),
        offset=pos.val,
      )
    }
    id
  }
}

///|
fn parse_descriptor(
  chars : Array[Char],
  pos : Ref[Int32],
) -> Descriptor raise SymbolParseError {
  let ch = chars[pos.val]
  if ch == '[' {
    pos.val += 1
    let name = read_identifier(chars, pos)
    if pos.val >= chars.length() || chars[pos.val] != ']' {
      let act = if pos.val < chars.length() {
        chars[pos.val].to_string()
      } else {
        "<eof>"
      }
      raise UnexpectedChar(expected="]", actual=act, offset=pos.val)
    }
    pos.val += 1
    return { name, disambiguator: "", suffix: TypeParameter, }
  }
  if ch == '(' {
    pos.val += 1
    let name = read_identifier(chars, pos)
    if pos.val >= chars.length() || chars[pos.val] != ')' {
      let act = if pos.val < chars.length() {
        chars[pos.val].to_string()
      } else {
        "<eof>"
      }
      raise UnexpectedChar(expected=")", actual=act, offset=pos.val)
    }
    pos.val += 1
    return { name, disambiguator: "", suffix: Parameter, }
  }
  let name = read_identifier(chars, pos)
  if pos.val >= chars.length() {
    raise UnexpectedChar(
      expected="descriptor suffix",
      actual="<eof>",
      offset=pos.val,
    )
  }
  let suffix_ch = chars[pos.val]
  pos.val += 1
  match suffix_ch {
    '/' => { name, disambiguator: "", suffix: Namespace, }
    '#' => { name, disambiguator: "", suffix: Type, }
    '.' => { name, disambiguator: "", suffix: Term, }
    ':' => { name, disambiguator: "", suffix: Meta, }
    '!' => { name, disambiguator: "", suffix: Macro, }
    '(' => {
      let disambig = read_simple_ident(chars, pos)
      if pos.val + 1 >= chars.length() ||
        chars[pos.val] != ')' ||
        chars[pos.val + 1] != '.' {
        raise InvalidDisambiguator(offset=pos.val)
      }
      pos.val += 2
      { name, disambiguator: disambig, suffix: Method, }
    }
    _ =>
      raise UnexpectedChar(
        expected="descriptor suffix",
        actual=suffix_ch.to_string(),
        offset=pos.val - 1,
      )
  }
}

///|
/// Parse a SCIP symbol string according to the official EBNF grammar.
pub fn parse_symbol(raw : String) -> ScipSymbol raise SymbolParseError {
  if raw.is_empty() {
    raise EmptySymbol
  }
  if is_local_fast(raw) {
    let id = raw.clamped_view(start=6, end=raw.length()).to_owned()
    if !is_simple_ident(id) {
      raise InvalidLocalId(offset=6)
    }
    return Local(id)
  }
  let chars = raw.to_array()
  let pos = Ref(0)
  let scheme = read_space_escaped_field(chars, pos, "scheme")
  if scheme == "local" {
    raise MissingHeaderField(field="package", offset=pos.val)
  }
  let raw_mgr = read_space_escaped_field(chars, pos, "manager")
  let raw_pkg = read_space_escaped_field(chars, pos, "package_name")
  let raw_ver = read_space_escaped_field(chars, pos, "version")
  let pkg : PackageId = {
    manager: if raw_mgr == "." {
      ""
    } else {
      raw_mgr
    },
    name: if raw_pkg == "." {
      ""
    } else {
      raw_pkg
    },
    version: if raw_ver == "." {
      ""
    } else {
      raw_ver
    },
  }
  if pos.val >= chars.length() {
    raise MissingDescriptors
  }
  let descriptors : Array[Descriptor] = []
  while pos.val < chars.length() {
    descriptors.push(parse_descriptor(chars, pos))
  }
  Global({ scheme, pkg, descriptors, })
}
