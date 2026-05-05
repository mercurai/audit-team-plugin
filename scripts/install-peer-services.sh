#!/usr/bin/env bash
# Install scripts/choir-peer@.service (+ the orchestrator-heartbeat timer
# pair when --heartbeat is passed, or the peer-heartbeat timer when
# --peer-heartbeat is passed) into ~/.config/systemd/user/, substituting
# $HOME and the repo path at install time (systemd does not interpolate
# $HOME in unit files).
#
# Idempotent — overwrites + reloads.
#
# After install:
#   systemctl --user enable --now choir-peer@<peer-name>.service
#
# All 8 continuous peers at once:
#   for p in audit-lead pr-auditor closure-auditor \
#            merge-executor triage-executor triage-monitor \
#            lessons-validator watchdog; do
#     systemctl --user enable --now "choir-peer@${p}.service"
#   done
#
# Layer-3 orchestrator heartbeat (#430):
#   scripts/install-peer-services.sh --heartbeat
#   systemctl --user enable --now choir-orchestrator-heartbeat.timer
#
# Peer screen-death heartbeat timer (#575):
#   scripts/install-peer-services.sh --peer-heartbeat
#   for p in audit-lead pr-auditor closure-auditor \
#            merge-executor triage-executor triage-monitor \
#            lessons-validator watchdog; do
#     systemctl --user enable --now "choir-peer-heartbeat@${p}.timer"
#   done

set -euo pipefail

INSTALL_HEARTBEAT=0
INSTALL_PEER_HEARTBEAT=0
INSTALL_PR_AUDITOR=0
for arg in "$@"; do
  case "$arg" in
    --heartbeat)      INSTALL_HEARTBEAT=1 ;;
    --peer-heartbeat) INSTALL_PEER_HEARTBEAT=1 ;;
    --pr-auditor)     INSTALL_PR_AUDITOR=1 ;;
    *) echo "error: unknown flag: $arg" >&2; exit 2 ;;
  esac
done

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${REPO_DIR}/scripts/choir-peer@.service"
DEST_DIR="${HOME}/.config/systemd/user"
DEST="${DEST_DIR}/choir-peer@.service"

if [[ ! -f "$SRC" ]]; then
  echo "error: source unit not found at $SRC" >&2
  exit 1
fi
if ! command -v systemctl >/dev/null 2>&1; then
  echo "error: systemctl not on PATH; this installer requires systemd" >&2
  exit 1
fi

mkdir -p "$DEST_DIR"

install_unit() {
  local src="$1"
  local dest="${DEST_DIR}/$(basename "$src")"
  sed \
    -e "s|%h/repos/mercurai/cc-bridge|${REPO_DIR}|g" \
    -e "s|%h|${HOME}|g" \
    "$src" > "$dest"
  echo "✓ installed ${dest}"
}

install_unit "$SRC"

if [[ "$INSTALL_PR_AUDITOR" == "1" ]]; then
  PR_AUDITOR_SRC="${REPO_DIR}/scripts/choir-pr-auditor.service"
  if [[ ! -f "$PR_AUDITOR_SRC" ]]; then
    echo "error: pr-auditor unit not found at $PR_AUDITOR_SRC" >&2
    exit 1
  fi
  install_unit "$PR_AUDITOR_SRC"
  echo ""
  echo "Before enabling, ensure the bot-token env file exists:"
  echo "  mkdir -p ~/.config/choir"
  echo "  echo 'CHOIR_BOT_TOKEN=<token>' > ~/.config/choir/bot-token.env"
  echo "  chmod 600 ~/.config/choir/bot-token.env"
  echo ""
  echo "Then enable the pr-auditor unit:"
  echo "  systemctl --user enable --now choir-pr-auditor.service"
  echo ""
  echo "Status: systemctl --user status choir-pr-auditor"
  echo "Logs:   journalctl --user -u choir-pr-auditor -f"
fi

if [[ "$INSTALL_HEARTBEAT" == "1" ]]; then
  HEARTBEAT_SVC="${REPO_DIR}/scripts/choir-orchestrator-heartbeat.service"
  HEARTBEAT_TIMER="${REPO_DIR}/scripts/choir-orchestrator-heartbeat.timer"
  if [[ ! -f "$HEARTBEAT_SVC" ]] || [[ ! -f "$HEARTBEAT_TIMER" ]]; then
    echo "error: heartbeat units not found in ${REPO_DIR}/scripts/" >&2
    exit 1
  fi
  install_unit "$HEARTBEAT_SVC"
  install_unit "$HEARTBEAT_TIMER"
fi

if [[ "$INSTALL_PEER_HEARTBEAT" == "1" ]]; then
  PEER_HEARTBEAT_TIMER="${REPO_DIR}/scripts/choir-peer-heartbeat@.timer"
  if [[ ! -f "$PEER_HEARTBEAT_TIMER" ]]; then
    echo "error: peer heartbeat timer not found at ${PEER_HEARTBEAT_TIMER}" >&2
    exit 1
  fi
  install_unit "$PEER_HEARTBEAT_TIMER"
fi

systemctl --user daemon-reload
echo ""
echo "Enable all 8 continuous peers:"
echo ""
echo "  for p in audit-lead pr-auditor closure-auditor \\"
echo "           merge-executor triage-executor triage-monitor \\"
echo "           lessons-validator watchdog; do"
echo "    systemctl --user enable --now \"choir-peer@\${p}.service\""
echo "  done"
echo ""
echo "Or individually:"
echo "  systemctl --user enable --now choir-peer@audit-lead.service"
echo ""
echo "Status: systemctl --user status 'choir-peer@*'"
echo "Logs:   journalctl --user -u 'choir-peer@*' -f"
if [[ "$INSTALL_HEARTBEAT" == "1" ]]; then
  echo ""
  echo "Enable the orchestrator heartbeat timer (#430):"
  echo "  systemctl --user enable --now choir-orchestrator-heartbeat.timer"
  echo "Status: systemctl --user list-timers --user | grep heartbeat"
fi
if [[ "$INSTALL_PEER_HEARTBEAT" == "1" ]]; then
  echo ""
  echo "Enable the peer heartbeat timers (#575) — one per peer:"
  echo ""
  echo "  for p in audit-lead pr-auditor closure-auditor \\"
  echo "           merge-executor triage-executor triage-monitor \\"
  echo "           lessons-validator watchdog; do"
  echo "    systemctl --user enable --now \"choir-peer-heartbeat@\${p}.timer\""
  echo "  done"
  echo ""
  echo "Disable for a single peer (maintenance window):"
  echo "  systemctl --user mask choir-peer-heartbeat@<peer>.timer"
  echo "Observe re-invocations:"
  echo "  journalctl -t choir-heartbeat -f"
  echo "  journalctl -t choir-heartbeat | grep restarted"
fi
