///|
test "relative import path normalization and fallback document skeleton" {
  assert_eq(
    @indexer_ts.resolve_relative_import("src/app/main.ts", "../graph/types"),
    Some("src/graph/types"),
  )
  assert_eq(
    @indexer_ts.resolve_relative_import("main.ts", "../../escape"),
    None,
  )
  let doc = @indexer_ts.index_fallback_file(
    {
      relative_path: "src/app/main.ts",
      language: TypeScript,
      content: "export function hi() {}\n",
    },
    @indexer_ts.LangProfile::typescript(),
  )
  assert_eq(doc.language, "TypeScript")
}
