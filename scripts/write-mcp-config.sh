#!/usr/bin/env bash
# Emit the per-session MCP config that `choir spawn` writes via
# writeSessionMcpConfig() in src/commands/mcp-config.ts. Systemd-invoked
# scripts (orchestrator-start.sh, peer-start.sh) source/invoke this so
# they launch CC with the same --mcp-config contract the CLI uses,
# instead of relying on installed_plugins.json (which drifts on version
# bumps) or the project .mcp.json approval gate (which blocks first-run
# boot inside a detached screen).
#
# Usage:
#   scripts/write-mcp-config.sh <peer-name> <repo-root>
# Prints the absolute path of the config file on stdout.

set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <peer-name> <repo-root>" >&2
  exit 2
fi

PEER="$1"
REPO_ROOT="$2"

STATE_DIR="${CHOIR_STATE_DIR:-${HOME}/.claude/channels/choir}"
MCP_CONFIG_DIR="${STATE_DIR}/mcp-configs"
MCP_CONFIG_PATH="${MCP_CONFIG_DIR}/${PEER}.json"
mkdir -p "$MCP_CONFIG_DIR"

# Keep JSON shape in lockstep with writeSessionMcpConfig() in
# src/commands/mcp-config.ts — any drift silently breaks plugin load.
python3 - "$MCP_CONFIG_PATH" "$REPO_ROOT" <<'PY'
import json, sys
cfg_path, repo_root = sys.argv[1], sys.argv[2]
cfg = {
  "mcpServers": {
    "choir": {
      "command": "bun",
      "args": ["run", "--cwd", repo_root, "--silent", "start"]
    }
  }
}
with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2)
    f.write("\n")
PY

echo "$MCP_CONFIG_PATH"
