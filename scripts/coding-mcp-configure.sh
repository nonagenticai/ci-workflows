#!/usr/bin/env bash
# Generate the coding MCP config in the CURRENT job's RUNNER_TEMP.
#
# The reusable coding-mcp workflow publishes a binaries-only artifact from its setup job. That
# job's RUNNER_TEMP does not exist in a consumer job, so the consumer job downloads the artifact
# into its own RUNNER_TEMP and runs this script there. CODING_TOKEN is read from the consumer
# job's own environment (never from the artifact) and is written only into the 0600 mcp.json.
#
# Usage:
#   CODING_TOKEN=... CODING_URL=... CODING_TENANT=... CODING_MCP_JOURNAL=... \
#     bash scripts/coding-mcp-configure.sh [CFG_DIR]
#
# CFG_DIR defaults to $RUNNER_TEMP/coding-mcp. It must contain bin/coding and bin/coding-mcp
# (download the artifact with `path: ${{ runner.temp }}/coding-mcp/bin`). Prints
# mcp_config=, settings= and bin_dir=, and records a notice when CODING_TOKEN is empty.
set -euo pipefail

cfg="${1:-${RUNNER_TEMP:?RUNNER_TEMP must be set}/coding-mcp}"
bin="$cfg/bin"

for name in coding coding-mcp; do
  if [ ! -f "$bin/$name" ]; then
    echo "ERROR: $bin/$name is missing; download the coding-mcp binaries artifact into $bin first." >&2
    exit 2
  fi
  chmod 0755 "$bin/$name"
done

url="${CODING_URL:-https://api.nonagentic.ai/coding}"
tenant="${CODING_TENANT:-nonagentic}"
journal="${CODING_MCP_JOURNAL:-$cfg/journal.ndjson}"
token="${CODING_TOKEN:-}"
if [ -z "$token" ]; then
  echo "::notice title=coding-mcp::CODING_TOKEN is empty; the generated MCP config carries no bearer token (use an in-cluster URL or unauthenticated calls only)."
fi

python3 - "$bin" "$cfg" "$url" "$tenant" "$journal" <<'PY'
import json
import os
import sys

bin_dir, cfg, url, tenant, journal = sys.argv[1:]
token = os.environ.get("CODING_TOKEN", "")
mcp = {
    "mcpServers": {
        "coding": {
            "command": f"{bin_dir}/coding-mcp",
            "env": {
                "CODING_URL": url,
                "CODING_TENANT": tenant,
                "CODING_TOKEN": token,
                "CODING_MCP_JOURNAL": journal,
            },
        }
    }
}
settings = {
    "hooks": {
        "PreToolUse": [
            {
                "matcher": "*",
                "hooks": [
                    {"type": "command", "command": f"{bin_dir}/coding mcp-hook"}
                ],
            }
        ]
    }
}
for name, doc in (("mcp.json", mcp), ("settings.json", settings)):
    path = os.path.join(cfg, name)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(doc, handle, indent=2)
        handle.write("\n")
    os.chmod(path, 0o600)
PY

echo "mcp_config=$cfg/mcp.json"
echo "settings=$cfg/settings.json"
echo "bin_dir=$bin"
