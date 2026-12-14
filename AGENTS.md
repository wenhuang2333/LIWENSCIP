# liwenscip Agent Development Guidelines

This repository follows MoonBit 1.0 modern module conventions (`moon.mod` + `moon.pkg`).

## Architectural Invariants

1. **Pure Core vs I/O Shell**:
   - `src/pb_wire`, `src/span`, `src/scip_symbol`, `src/scip_model`, `src/token_port`, `src/graph`, `src/ppr`, `src/repomap`, `src/chunker`, `src/engine`, and root `.` MUST remain free of filesystem, network, process, or C-FFI dependencies and pass `moon test --target all`.
   - File I/O, process invocation, MCP transport, and JS/Wasm-GC bindings live strictly in Layer 4 (`src/cmd/cli`, `src/cmd/mcp`, `src/web_wasm`).
2. **Coding Conventions**:
   - Separate top-level declarations with `///|`.
   - Use prefix `#derive(...)` attributes instead of trailing `derive(...)`.
   - Keep test helper types `priv` to avoid `implicit_impl_as_method` warnings.
   - Use `@debug.Debug` + `debug_inspect` for structural snapshots; use `assert_eq` for deterministic numeric/protocol results.
3. **Quality Gate**:
   Before completing any milestone, run:
   ```bash
   moon info && moon fmt && moon check --deny-warn && moon test --target all
   ```
