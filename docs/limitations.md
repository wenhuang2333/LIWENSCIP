# Honest Engineering Boundaries & Limitations

1. **`scip-liwen` Static Analysis Scope**:
   - Uses explicit package qualifiers (`@pkg.ident`), `.mbti` contracts, and single-pass intra-procedural local type propagation instead of a full Hindley-Milner solver.
   - Method calls on unresolved receivers with $>2$ candidates or common trait names (`to_string`, `new`, `equal`, `compare`, `hash`) are conservatively dropped to protect PPR precision.
   - Target-conditional files (`#cfg(...)`) are indexed in union view rather than separate per-target index variants.
2. **Multi-Language Fallback (`indexer_ts`)**:
   - `scip-treesitter` provides lightweight lexical-scope-filtered extraction for TypeScript and Python only. For full compiler-grade semantics in TS/Rust/Go/Java, import indexes from official `scip-*` indexers.
3. **Cross-Repository Federation**:
   - `RepoEngine` currently operates on a single workspace index; multi-index `.scip` federation and `external_symbols` cross-repo linking are scheduled for `v0.2`.
