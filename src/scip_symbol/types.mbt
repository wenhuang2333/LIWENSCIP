///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) enum DescriptorSuffix {
  Namespace
  Type
  Term
  Method
  TypeParameter
  Parameter
  Meta
  Macro
}

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct Descriptor {
  name : String
  disambiguator : String
  suffix : DescriptorSuffix
}

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct PackageId {
  manager : String
  name : String
  version : String
}

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) struct GlobalSymbol {
  scheme : String
  pkg : PackageId
  descriptors : Array[Descriptor]
}

///|
#derive(Eq, Compare, Hash, @debug.Debug)
pub(all) enum ScipSymbol {
  Local(String)
  Global(GlobalSymbol)
}

///|
#derive(Eq, @debug.Debug)
pub suberror SymbolParseError {
  EmptySymbol
  InvalidLocalId(offset~ : Int32)
  MissingHeaderField(field~ : String, offset~ : Int32)
  UnexpectedChar(expected~ : String, actual~ : String, offset~ : Int32)
  UnterminatedEscape(offset~ : Int32)
  MissingDescriptors
  InvalidDisambiguator(offset~ : Int32)
}

///|
pub impl Show for SymbolParseError with fn output(self, logger) {
  logger.write_string(@debug.to_string(self))
}

///|
/// O(1) prefix check for local SCIP symbols.
pub fn is_local_fast(raw : String) -> Bool {
  raw.has_prefix("local ")
}

///|
/// Return the parent enclosing global symbol by dropping the innermost descriptor.
pub fn parent_symbol(sym : GlobalSymbol) -> GlobalSymbol? {
  if sym.descriptors.length() <= 1 {
    return None
  }
  let parent_descs : Array[Descriptor] = []
  for i = 0; i < sym.descriptors.length() - 1; i = i + 1 {
    parent_descs.push(sym.descriptors[i])
  }
  Some({ scheme: sym.scheme, pkg: sym.pkg, descriptors: parent_descs, })
}

///|
/// Return the human-readable leaf name of a SCIP symbol.
pub fn short_name(sym : ScipSymbol) -> String {
  match sym {
    Local(id) => id
    Global(g) => {
      for i = g.descriptors.length() - 1; i >= 0; i = i - 1 {
        let d = g.descriptors[i]
        if d.suffix != Parameter {
          return d.name
        }
      }
      if g.descriptors.length() > 0 {
        g.descriptors[g.descriptors.length() - 1].name
      } else {
        ""
      }
    }
  }
}
