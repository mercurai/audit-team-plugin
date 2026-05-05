# audit-team-plugin

Distributable audit-team peers for choir swarms.

Part of [choir-marketplace](https://github.com/mercurai/choir-marketplace).

## Peers shipped

- **pr-auditor** — reviews PR diffs, posts verdicts (90s cadence)
- **closure-auditor** — verifies closed issues delivered claimed work
- **merge-executor** — admin-merges approved PRs
- **triage-executor** — closes stale issues, applies labels
- **triage-monitor** — periodic scan + flag for re-triage
- **audit-lead** — escalation decisions
- **lessons-validator** — captures session lessons

## Installation

```bash
claude plugin marketplace add mercurai/choir-marketplace
claude plugin install audit-team-plugin

# Provision systemd units
audit-team install
# This installs systemd/choir-peer@.service to ~/.config/systemd/user/

# Enable peers
systemctl --user enable --now choir-peer@pr-auditor
systemctl --user enable --now choir-peer@closure-auditor
systemctl --user enable --now choir-peer@merge-executor
systemctl --user enable --now choir-peer@triage-executor
systemctl --user enable --now choir-peer@triage-monitor
```

## Dependencies

This plugin depends on:

- `mercurai-cc-vault` — closure-auditor writes session docs to the vault
- `choir-cc-plugin` — peers communicate via choir's MCP channels

## Per-peer model assignment

This plugin's peer-start.sh respects the [#925 model resolution cascade](https://github.com/mercurai/choir/pull/926):

1. `CHOIR_PEER_MODEL` env var (highest)
2. `.choir/peer-models.yaml` `peers.<name>` entry
3. Dispatch frontmatter `model:` field
4. `.choir/peer-models.yaml` `default` entry
5. Hardcoded fallback `sonnet`

Pair with [peer-models-plugin](https://github.com/mercurai/peer-models-plugin) for cost-optimized presets.

## Source

Extracted from [mercurai/choir](https://github.com/mercurai/choir) `dispatches/audit-team/` per [#938](https://github.com/mercurai/choir/issues/938).
