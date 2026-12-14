name = "zhanshishan/liwenscip"

version = "0.1.0"

readme = "README.mbt.md"

repository = "https://github.com/wenhuang2333/LIWENSCIP"

license = "Apache-2.0"

keywords = [
  "scip",
  "code-intelligence",
  "repomap",
  "pagerank",
  "mcp",
  "ast",
  "wasm",
]

description = "Pure MoonBit SCIP code intelligence kernel, scip-liwen native indexer, incremental symbol graph & denoised PPR RepoMap compiler."

preferred_target = "native"

source = "src"

import {
  "moonbitlang/parser@0.4.10",
  "moonbitlang/moon_config@0.4.6",
  "moonbitlang/lexer@0.4.5",
  "moonbit-community/treesitter@0.1.1",
  "moonbitstack/moontoken@0.2.2",
  "colmugx/mcp@0.22.0",
  "moonbitlang/x@0.5.10",
}
