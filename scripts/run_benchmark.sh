#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-.}"
COMMITS="${2:-150}"

echo "==> Running Git Commit Recall@Budget benchmark on ${REPO_DIR} (${COMMITS} commits)"
moon run --release src/cmd/cli -- eval \
  --repo "${REPO_DIR}" \
  --commits "${COMMITS}" \
  --budgets 1024,2048,4096,8192 \
  --baselines flat,bm25,raw_ppr,ppr \
  --format markdown \
  --out docs/benchmarks_latest.md
