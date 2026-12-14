#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT_DIR}"

TMP_SCIP="${TMPDIR:-/tmp}/liwenscip_quickstart.scip"
trap 'rm -f "${TMP_SCIP}"' EXIT

echo "==> 1. Indexing examples/mini_workspace into ${TMP_SCIP}"
moon run src/cmd/cli -- index \
  --root examples/mini_workspace \
  --embed-text \
  --no-cache \
  --out "${TMP_SCIP}"

echo ""
echo "==> 2. Inspecting & verifying SCIP Protobuf round-trip"
moon run src/cmd/cli -- inspect \
  --index "${TMP_SCIP}" \
  --verify-roundtrip \
  --format json

echo ""
echo "==> 3. Compiling token-budgeted PPR RepoMap (focus=main.mbt, budget=512)"
moon run src/cmd/cli -- map \
  --index "${TMP_SCIP}" \
  --root examples/mini_workspace \
  --focus main.mbt \
  --budget 512 \
  --line-numbers

echo ""
echo "==> 4. Querying symbol definitions & callees for compute_rank"
moon run src/cmd/cli -- refs \
  --index "${TMP_SCIP}" \
  --symbol compute_rank \
  --mode defs
moon run src/cmd/cli -- refs \
  --index "${TMP_SCIP}" \
  --symbol compute_rank \
  --mode callees

echo ""
echo "==> 5. Emitting AST/SCIP-aligned semantic chunks"
moon run src/cmd/cli -- chunk \
  --index "${TMP_SCIP}" \
  --root examples/mini_workspace \
  --max-tokens 256
