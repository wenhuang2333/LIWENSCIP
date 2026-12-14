# liwenscip Benchmarks & Verification Report

> All figures below were directly measured on Apple Silicon macOS with `moon 0.1.20261126`.

## 1. 50K-Edge Graph & PPR Microbenchmarks (`moon bench --release src/ppr`)

Synthetic 250-file, 2,000-symbol, ~50K-edge heterogeneous graph (`tolerance = 1e-6`, `alpha = 0.85`):

| Benchmark | Mean ± σ | Min … Max |
| :--- | ---: | ---: |
| `compile_csr_50k` | **3.37 ms ± 43.17 µs** | 3.32 ms … 3.47 ms |
| `ppr_cold_50k` | **2.26 ms ± 25.71 µs** | 2.23 ms … 2.31 ms |
| `ppr_warm_50k` | **371.41 µs ± 14.57 µs** | 360.80 µs … 409.04 µs |

## 2. Real Codebase Indexing & Protocol Round-Trip Verification

| Target Codebase / Indexer | Documents | Occurrences | Defined Symbols | `.scip` Size | Round-Trip (`decode->encode->decode`) |
| :--- | ---: | ---: | ---: | ---: | :---: |
| `zhanshishan/liwenscip` (self-hosted, `--embed-text`) | 74 | 12,661 | 734 | 1,061,355 B | **PASS (`roundtrip_ok: true`)** |
| `moonbitlang/core` (`~/.moon/lib/core`) | 1,555 | 300,597 | 18,007 | 20,189,120 B | **PASS (`roundtrip_ok: true`)** |
| External `rust-analyzer scip` (multi-file Rust probe) | 2 | 22 | 6 | 2.2 KB | **PASS (`roundtrip_ok: true`)** |

## 3. Wasm-GC Playground Bundle & Runtime Latency (Node.js)

Measured on `web/public/wasm/liwenscip.wasm` loading `web/public/presets/liwenscip_self.scip` (74 docs, 734 symbols, 1.06 MB):

- **Wasm-GC stripped binary (`--release --strip`)**: **234,240 bytes (228.8 KB)** (target `< 350 KB`)
- **Frontend Vite + TS production bundle**: `index.html` 3.09 KB + JS 4.60 KB
- **Chunked `.scip` upload + streaming decode + graph build**: **37.24 ms**
- **PPR + 2-stage RepoMap (`budget = 2048`, focus `src/ppr/csr.mbt`)**: **8.89 ms**, `2041 / 2048` tokens (99.66% utilization, 64.2x compression), subgraph 25 nodes / 88 edges

## 4. Multi-Target Correctness & QuickCheck Invariants

- `moon test --target all`: all unit tests and 8 QuickCheck invariants (**P1–P8**, 200–500 randomized cases each) pass across `wasm`, `wasm-gc`, `js`, and `native`.
- Live MCP JSON-RPC 2.0 (`2026-07-28` stdio transport via `tests/mcp/test_mcp.py`): verified `tools/list`, `index_status`, `repo_map`, `find_symbol_refs`, `symbol_outline`, `notify_file_changed`, `resources/read`, `prompts/get`, and path-traversal rejection.

## 5. Offline Git Commit Recall@Budget (`liwenscip eval`)

`liwenscip eval` end-to-end Git commit extraction and 4-baseline (`flat`, `bm25`, `raw_ppr`, `liwenscip_ppr`) evaluation is verified on synthetic multi-commit Git repos; run `./scripts/run_benchmark.sh <local-moonbit-core-git-clone> 150` against a full Git clone of `moonbitlang/core` to generate the 150-commit ablation table.
