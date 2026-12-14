#!/usr/bin/env bash
set -euo pipefail

# Official SCIP inbound round-trip & outbound scip-liwen compliance check.
# Usage: ./scripts/diff_interop.sh <external.scip> [moonbit_repo_dir]

EXTERNAL_SCIP="${1:-}"
MBT_REPO="${2:-.}"

if ! command -v scip >/dev/null 2>&1; then
  echo "[WARN] Official 'scip' CLI not found in PATH. Install from https://github.com/sourcegraph/scip/releases"
  exit 1
fi

echo "==> Generating scip-liwen index for ${MBT_REPO}"
moon run src/cmd/cli -- index --root "${MBT_REPO}" --out /tmp/liwenscip_self.scip
scip lint /tmp/liwenscip_self.scip
scip stats --from /tmp/liwenscip_self.scip

if [[ -n "${EXTERNAL_SCIP}" ]]; then
  echo "==> Verifying inbound round-trip on ${EXTERNAL_SCIP}"
  scip stats --from "${EXTERNAL_SCIP}"
  moon run src/cmd/cli -- inspect --index "${EXTERNAL_SCIP}" --verify-roundtrip --format json
fi
