# liwenscip

[![CI](https://github.com/wenhuang2333/LIWENSCIP/actions/workflows/ci.yml/badge.svg)](https://github.com/wenhuang2333/LIWENSCIP/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

> Pure MoonBit SCIP code intelligence kernel, `scip-liwen` native MoonBit indexer, incremental heterogeneous symbol graph, and IDF-denoised Personalized PageRank (PPR) RepoMap compiler.

## Project Goals

Modern AI coding agents and developer tools need compact, structurally accurate repository context under strict token budgets. `liwenscip` implements a full, zero-external-service code intelligence pipeline in **MoonBit** centered on the [SCIP](https://github.com/sourcegraph/scip) protocol:

1. **Standards-Compliant SCIP Kernel (`pb_wire`, `span`, `scip_symbol`, `scip_model`)**: Zero-dependency Protobuf v3 streaming codec and 2026 `scip.proto` data model (`SingleLineRange` / `MultiLineRange`, `Signature`, `Diagnostic`, 8 descriptor suffixes) with UTF-8/16/32 coordinate conversion.
2. **Native MoonBit Indexer (`scip-liwen` / `indexer_mbt`) & Fallback (`indexer_ts`)**: Semantic indexing built on `moonbitlang/parser`, `moonbitlang/moon_config`, and `.mbti` interface contracts with intra-procedural local type propagation and ambiguity suppression, plus lightweight Tree-sitter fallback (`indexer_ts`) for TypeScript/Python.
3. **Incremental Symbol Graph & Denoised PPR (`graph`, `ppr`, `repomap`, `chunker`, `engine`)**:
   - 4-reverse-contribution-table `SymbolGraph` supporting exact $O(|\Delta E|)$ document rollback/upsert.
   - $O(N)$ interval-stack call graph derivation.
   - Lazy CSR compilation + IDF-denoised heterogeneous PPR with Warm-Start acceleration.
   - Hierarchical outline RepoMap compiler with 2-stage binary-search + knapsack token packing and AST/SCIP semantic chunker.
4. **Multi-Surface Delivery (`cmd/cli`, `cmd/mcp`, `web_wasm`)**: Native CLI (`liwenscip`), MCP JSON-RPC 2.0 Server (`liwenscip-mcp`), and browser Wasm-GC / static HTML Playground (`examples/demo.html`, `web/`).

## Repository Structure

```text
.
├── moon.mod                  # MoonBit module manifest (zhanshishan/liwenscip)
├── LICENSE                   # Apache License 2.0 (OSI-approved)
├── README.md                 # Project guide, installation, usage, and reproducibility
├── README.mbt.md             # Executable library example verified by `moon test`
├── docs/                     # Architecture overview, benchmarks, and engineering limits
├── examples/
│   ├── mini_workspace/       # Minimal multi-file MoonBit project fixture
│   ├── quickstart.sh         # Reproducible end-to-end CLI demo script
│   └── demo.html             # Standalone static HTML demo (snapshot + live Wasm-GC)
├── scripts/
│   ├── build_web.sh          # Build Wasm-GC & JS fallback artifacts into web/public/wasm/
│   ├── diff_interop.sh       # SCIP CLI interop & round-trip check
│   └── run_benchmark.sh      # Git commit Recall@Budget evaluation harness
├── src/
│   ├── pb_wire/              # Streaming Protobuf v3 wire reader/writer
│   ├── span/                 # LineIndex & UTF-8/16/32 range utilities
│   ├── scip_symbol/          # SCIP symbol string parser & formatter
│   ├── scip_model/           # SCIP schema types & binary encoder/decoder
│   ├── token_port/           # Virtual package token counting interface
│   ├── token_moontoken/      # moontoken-backed token counter implementation
│   ├── indexer_mbt/          # Native MoonBit semantic indexer (scip-liwen)
│   ├── indexer_ts/           # Tree-sitter fallback indexer
│   ├── graph/                # Incremental SymbolGraph & call hierarchy
│   ├── ppr/                  # Lazy CSR & IDF-denoised PPR solver
│   ├── repomap/              # Outline tree & token-budgeted RepoMap compiler
│   ├── chunker/              # AST/SCIP-aligned semantic code chunker
│   ├── engine/               # Unified RepoEngine facade
│   ├── eval/                 # BM25 / PPR / flat Recall@Budget evaluator
│   ├── cmd/cli/              # Native CLI executable (`liwenscip`)
│   ├── cmd/mcp/              # MCP Server (`liwenscip-mcp`, stdio & HTTP)
│   └── web_wasm/             # Wasm-GC / JS browser exports
├── tests/
│   ├── cli/                  # CLI smoke test
│   ├── fixtures/             # Minimal fixture repository
│   └── mcp/                  # Python E2E MCP JSON-RPC 2.0 test suite
└── web/                      # Vite + TypeScript Wasm-GC Playground source
```

## Prerequisites & Installation

- **MoonBit Toolchain**: `moonc >= 1.0.0-rc1` (tested with `moon 0.1.20261126` / `moonc v1.0.0-rc1+3c0520448`)
- **Python 3** (optional, for running `tests/mcp/test_mcp.py`)
- **Node.js 20+** (optional, for rebuilding the Vite frontend in `web/`)

### Option A: Use as a MoonBit Library (from mooncakes.io)

```bash
moon add zhanshishan/liwenscip
```

### Option B: Build from Source

```bash
git clone https://github.com/wenhuang2333/LIWENSCIP.git
cd LIWENSCIP
moon update
moon check --deny-warn
```

## Quickstart & Reproducible Examples

### 1. Run the Minimal End-to-End Quickstart

The repository includes a self-contained 2-file MoonBit project in `examples/mini_workspace/` and an end-to-end script `examples/quickstart.sh`:

```bash
./examples/quickstart.sh
```

This script executes the full pipeline:
1. Indexes `examples/mini_workspace` into a standard `.scip` binary file;
2. Runs `inspect --verify-roundtrip` (`decode -> encode -> decode`) and verifies structural equality;
3. Compiles a 512-token PPR RepoMap focused on `main.mbt`;
4. Queries symbol definitions and cross-file call hierarchy (`compute_rank`);
5. Emits AST/SCIP-aligned JSONL semantic chunks.

### 2. Minimal Library Usage (`README.mbt.md`)

Verified directly by `moon test`:

```moonbit
let raw = "scip-liwen mooncakes zhanshishan/liwenscip 0.1.0 src/graph/SymbolGraph#"
let sym = @liwenscip.parse_symbol(raw)
assert_eq(@liwenscip.format_symbol(sym), raw)
```

### 3. CLI Usage

```bash
# Index a MoonBit repository into index.scip
moon run --release src/cmd/cli -- index --root . --embed-text --out index.scip

# Inspect and verify binary SCIP round-trip equivalence
moon run --release src/cmd/cli -- inspect --index index.scip --verify-roundtrip --format json

# Compile a token-budgeted RepoMap focused on specific files
moon run --release src/cmd/cli -- map --index index.scip --root . --focus src/ppr/csr.mbt --budget 2048 --line-numbers

# Query definitions, references, implementations, callers, or callees
moon run --release src/cmd/cli -- refs --index index.scip --symbol CompiledCsr --mode defs
moon run --release src/cmd/cli -- refs --index index.scip --symbol compile_csr --mode callees

# Emit semantic chunks as JSONL
moon run --release src/cmd/cli -- chunk --index index.scip --root . --max-tokens 512

# Run offline Git commit Recall@Budget evaluation
moon run --release src/cmd/cli -- eval --repo . --commits 20 --budgets 1024,2048,4096
```

### 4. MCP Server (`liwenscip-mcp`)

Build and start the MCP server over stdio (or `--transport http --port 8765`):

```bash
moon build --release src/cmd/mcp
./_build/native/release/build/cmd/mcp/mcp.exe --root /path/to/workspace --transport stdio
```

Exposed MCP tools: `repo_map`, `find_symbol_refs`, `call_hierarchy`, `symbol_outline`, `notify_file_changed`, and `index_status`, plus resources (`scip://workspace/stats`, `scip://workspace/files`) and prompt `task_context_pack`.

Run the automated MCP JSON-RPC 2.0 end-to-end test suite (including path-traversal sandbox checks):

```bash
moon build src/cmd/mcp
python3 tests/mcp/test_mcp.py
```

### 5. Static HTML & Wasm-GC Playground Demo

- **Zero-setup Static HTML Demo**: Open `examples/demo.html` directly in any browser (`file://`). It includes authentic pre-indexed snapshots of `liwenscip` with interactive focus switching, IDF denoising toggle, PPR Top-25 subgraph canvas rendering, and compiled RepoMap inspection.
- **Live Wasm-GC Static Web Bundle**: Build the Wasm-GC (`~229 KB` stripped) + JS fallback + Vite static output and serve locally:

```bash
./scripts/build_web.sh
cd web && npm install && npm run build
python3 -m http.server -d dist 4173
```

Then open `http://localhost:4173` in a Wasm-GC-capable browser (Chrome/Edge/Firefox) to drop and analyze any `.scip` file completely client-side.

## Verification, Tests & Benchmarks

Run the full quality gate locally:

```bash
moon info
moon fmt
moon check --deny-warn
moon test --target all
moon test --target all --release
```

Run coverage and 50K-edge PPR microbenchmarks:

```bash
moon test --enable-coverage src/pb_wire src/span src/scip_symbol src/scip_model src/graph src/ppr src/repomap src/chunker
moon coverage analyze
moon bench --release src/ppr
```

See [docs/architecture.md](docs/architecture.md), [docs/benchmarks.md](docs/benchmarks.md), and [docs/limitations.md](docs/limitations.md) for architecture notes, measured numbers, and engineering scope.

## License

Licensed under the [Apache License, Version 2.0](LICENSE) (OSI-approved).
