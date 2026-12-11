# Agent usage helpers

C replacements for `hypr-agent-status` and
`omarchy-agent-usage-{claude,codex,grok,opencode,copilot,antigravity,google-ultra}`, built with Meson, yyjson, libcurl,
SQLite and GLib. The updater's `--force` and `--limits-only` flags remain accepted.

Collectors read Pi assistant usage under `${PI_AGENT_DIR:-$HOME/.pi/agent}/sessions`
and emit the pinned Omarchy panel's schema-version-1 records. Message content is
not included. Dates follow the local timezone; allowance reset timestamps use UTC.
The status command reads sorted JSON records from
`${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/usage`.

Claude reads `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json` without
copying, refreshing or rewriting credentials. It shows account-wide five-hour,
weekly and available model-specific subscription limits with reset times, not
local token or session totals. Missing limits remain unavailable, not zero.
Claude Code owns token refresh; start it when the widget reports paused limits.

Pi owns the other providers' credentials. OAuth refresh preserves profile fields and replaces
`auth.json` atomically at mode 0600. A failed save produces an explicit status and
stops the usage probe rather than using credentials that were not persisted.
These short-lived commands terminate with a value-free diagnostic on allocation
failure or allocation-size overflow, including JSON construction.
OpenCode Go uses the environment key first,
then Pi's models configuration, then its auth registry. A configured `!command`
is trusted shell configuration, executed with a 20-second timeout. Keys and
provider diagnostics never appear in display records or logs.

Copilot reads the GitHub OAuth token Pi stores for `github-copilot` and asks
GitHub's `copilot_internal/user` endpoint for monthly quotas. Limited quotas
become meters. GitHub reports metered seats as unlimited with no entitlement, so
that case becomes a `usageNoteText` line with the credits used, not a meter.
Unlimited means no seat quota, not free usage; billing budgets are not visible.

Antigravity CLI reads measured quota groups and reset times from
`agy -p /usage --output-format json`. The desktop IDE is not needed. Each probe
uses a private empty home and workspace, so user MCP servers, plugins and hooks
cannot start. Browser launchers are blocked, and a bounded systemd user unit reaps
all descendants. Sign in manually with `agy` first: probes use its native system
keyring login, not credentials copied from a file. File-only/SSH sign-ins are not
used by this isolated probe. The CLI owns token refresh. Missing or failed reports
remain unavailable, never zero; token totals, credit spend and plan labels are not
inferred. The CLI package is pinned to Google's published checksum and disables
self-updates; normal interactive `agy` retains its own settings and permissions.

Google AI Ultra (`google-ultra`) tracks local token, prompt and session usage for
the third-party coding agent pilot (`google-ai-plan`), whose monthly allowance is
separate from Google Antigravity and currently exposes no quota API. It opens
OpenCode's SQLite store (`${OPENCODE_DB:-${XDG_DATA_HOME:-$HOME/.local/share}/opencode/opencode.db}`)
read-only (`PRAGMA query_only = ON`) and merges matching Pi session logs under
`${PI_AGENT_DIR:-$HOME/.pi/agent}/sessions`, without reading OAuth credentials or
calling Google endpoints. Limits remain empty (no inferred percentage); the panel
shows a rolling 30-day and daily token summary line alongside local stats.

Provider URLs are fixed, authenticated requests never follow redirects, TLS checks
both certificate trust and hostname, and probes retain a 15-second connection/idle
timeout without imposing a whole-response deadline. `SSL_CERT_FILE` selects the CA bundle; Nix supplies its
public certificate store by default.

`nix build .#agent-usage` compiles all eight commands without running fixtures.
For manual migration verification, configure Meson with
`-Dfixtures=true --buildtype=debugoptimized`, then
run that build's `usage-checks` executable. The fixture executable is not installed. Fixtures never
use real credentials or live provider APIs; they are not flake or hook checks.
