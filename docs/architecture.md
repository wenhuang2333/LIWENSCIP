# liwenscip Architecture Overview

`liwenscip` follows a 5-layer Hexagonal Architecture centered on SCIP as the universal intermediate representation (IR):

1. **Layer 1 (Protocol Kernel)**: `pb_wire`, `span`, `scip_symbol`, `scip_model`, `token_port` (virtual package).
2. **Layer 2 (Ingestion)**: `indexer_mbt` (`scip-liwen`) and `indexer_ts` (pluggable Tree-sitter fallback).
3. **Layer 3 (Graph & Context Compiler)**: `graph` (4-reverse-table incremental store + $O(N)$ call derivation), `ppr` (lazy CSR + IDF-denoised heterogeneous PPR), `repomap` (hierarchical outline + 2-stage budget packer), `chunker` (AST/SCIP semantic chunking).
4. **Layer 3.5 (Session Facade)**: `engine::RepoEngine`.
5. **Layer 4 (Delivery Adapters)**: `cmd/cli`, `cmd/mcp`, `web_wasm`, `token_moontoken`, `eval`.

For benchmarks, verification measurements, and engineering scope limits, see [benchmarks.md](benchmarks.md) and [limitations.md](limitations.md).
