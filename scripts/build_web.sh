#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT_DIR}"

mkdir -p web/public/wasm

echo "==> Building Wasm-GC release artifact"
moon build --target wasm-gc --release --strip src/web_wasm
WASM_SRC="$(find _build/wasm-gc/release/build/web_wasm -name "*.wasm" | head -n 1)"
cp "${WASM_SRC}" web/public/wasm/liwenscip.wasm
ls -lh web/public/wasm/liwenscip.wasm

echo "==> Building JS fallback artifact"
moon build --target js --release src/web_wasm
JS_SRC="$(find _build/js/release/build/web_wasm -name "*.js" | head -n 1)"
cp "${JS_SRC}" web/public/wasm/liwenscip.fallback.js
ls -lh web/public/wasm/liwenscip.fallback.js
