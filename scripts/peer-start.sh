#!/usr/bin/env bash
# Start a choir peer in a detached `screen -dmS choir-<name>`, the same
# pattern the orchestrator uses post-#129/#130 and the same pattern
# `choir spawn` already produces — just split out so systemd can invoke
# it as the service ExecStart.
#
# Usage:
#   scripts/peer-start.sh <peer-name>
#
# Env (passed through to the peer):
#   CHOIR_EXPERTISE_PROJECT — overrides role-scoped claude-mem bucket
#   CHOIR_DISCORD_LISTEN    — opt-in to Discord relay
#   CHOIR_ARCHIVE           — enable archive-on-deliver

set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <peer-name>" >&2
  exit 1
fi
PEER="$1"
SCREEN_NAME="choir-${PEER}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Heartbeat log — lets systemd timer ticks show up in journalctl -t choir-heartbeat
# so we can grep for screen-died-restarted events retroactively.
logger -t choir-heartbeat "peer=${PEER} invoked"

# Idempotency: if the screen is already running, this is a no-op
# success. systemd reinvokes on restart; we don't want to fight it.
if screen -ls 2>/dev/null | grep -qE "\\.${SCREEN_NAME}[[:space:]]"; then
  echo "✓ ${SCREEN_NAME} already running"
  exit 0
fi

if ! command -v claude >/dev/null 2>&1; then
  echo "error: 'claude' not on PATH" >&2
  exit 1
fi

# Refuse to supervise peers that don't have a dispatch file — the
# dispatch is the contract; no dispatch, no peer. Continuous peers
# live under dispatches/<team>-team/<peer>.md.
dispatch_found=""
for candidate in \
  "${REPO_DIR}/dispatches/audit-team/${PEER}.md" \
  "${REPO_DIR}/dispatches/merge-team/${PEER}.md" \
  "${REPO_DIR}/dispatches/watchdog-team/${PEER}.md"; do
  if [[ -f "$candidate" ]]; then
    dispatch_found="$candidate"
    break
  fi
done
if [[ -z "$dispatch_found" ]]; then
  echo "error: no dispatch file found for peer '${PEER}' under ${REPO_DIR}/dispatches/*-team/" >&2
  echo "hint:  one-shot peers are NOT systemd-supervised — only continuous peers belong here" >&2
  exit 1
fi

# Per-session MCP config: same contract `choir spawn` writes via
# src/commands/mcp-config.ts. Without it the peer boots without the
# choir plugin (installed_plugins.json drift / project .mcp.json gate)
# and never registers with the hub.
MCP_CONFIG_PATH="$("${REPO_DIR}/scripts/write-mcp-config.sh" "${PEER}" "${REPO_DIR}")"

CC_FLAGS=(
  "--dangerously-load-development-channels"
  "plugin:choir@choir"
  "--mcp-config"
  "${MCP_CONFIG_PATH}"
  "--dangerously-skip-permissions"
  "--model"
  "${CHOIR_PEER_MODEL:-sonnet}"
)

ENV_PRELUDE="export CHOIR_NAME=${PEER}; export ENABLE_PROMPT_CACHING_1H=\"\${ENABLE_PROMPT_CACHING_1H:-1}\"; cd $(printf '%q' "$REPO_DIR")"

logger -t choir-heartbeat "peer=${PEER} screen-died-restarted"
screen -dmS "$SCREEN_NAME" bash -lc "${ENV_PRELUDE}; exec claude ${CC_FLAGS[*]@Q}"

# Give the peer a moment to establish the screen before systemd checks
# status. Spawn-time claude registration can take up to 15s per L20;
# this script only waits for the screen to be visible, which is fast.
for _ in 1 2 3 4 5; do
  if screen -ls 2>/dev/null | grep -qE "\\.${SCREEN_NAME}[[:space:]]"; then
    echo "✓ ${SCREEN_NAME} started (dispatch: ${dispatch_found#${REPO_DIR}/})"
    exit 0
  fi
  sleep 0.5
done

echo "error: screen '${SCREEN_NAME}' did not appear within 2.5s" >&2
exit 1
