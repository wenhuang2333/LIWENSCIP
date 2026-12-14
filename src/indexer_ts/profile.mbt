///|
#derive(Eq, @debug.Debug)
pub(all) enum FallbackLanguage {
  TypeScript
  Python
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct LangProfile {
  language : FallbackLanguage
  scip_language_name : String
  query_source : String
}

///|
pub fn LangProfile::typescript() -> LangProfile {
  {
    language: TypeScript,
    scip_language_name: "TypeScript",
    query_source: "(function_declaration name: (identifier) @def.func)",
  }
}

///|
pub fn LangProfile::python() -> LangProfile {
  {
    language: Python,
    scip_language_name: "Python",
    query_source: "(function_definition name: (identifier) @def.func)",
  }
}
