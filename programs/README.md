# Owned programs

Repository-owned C and Rust programs live here, regardless of which host or
Home Manager module installs them. Each program keeps its source, `default.nix`,
build definition and README together. Checks stay program-local; the existing
multi-command checks for the two compatibility collections live with those
collections. Small programs may use a flat source layout; larger ones use `src/`
and `include/`. Do not add directories
or change build systems merely to make every tree look identical.

`home/config/` holds static configuration and harness assets. `machines/` and
`modules/` own deployment and integration. Upstream package definitions live
in `packages/`; use `pkgs.local` to consume repo packages from Nix modules.

## Find a program

Platforms describe intended runtime scope, not a claim of native-host testing.
Read each program's README for its authorization boundary and manual checks.

| Source/package | Purpose | Existing commands or entry point | Scope |
| --- | --- | --- | --- |
| [agent-browser](agent-browser) | Sandboxed headless browser CLI with memory limits | `agent-browser` | Unix |
| [agent-usage](agent-usage) | Provider allowances and local LLM usage | `omarchy-agent-usage-*`, `hypr-agent-status` | Unix |
| [arxiv-status](arxiv-status) | Cached arXiv notification status | `hypr-arxiv-status` | Desktop |
| [audio-controls](audio-controls) | Wayland audio device and volume helpers | `audio-controls` | Linux desktop |
| [audiobook-library](audiobook-library) | Inspect source inventories and destination duplicates | `qbittorrent-inventory`, `source-target-duplicate-check`, `libation-inventory` | Unix |
| [audit-skills](audit-skills) | Audit skill metadata and deployment references | `audit-skills` | Unix |
| [aws-access-portal](aws-access-portal) | Authorized AWS portal login and credential export | MCP wrapper | Unix |
| [book-library](book-library) | Offline book and reference library CLI and MCP server | `book-library`, `mcp-books`, `mcp-books-local` | Linux |
| [check-flake-lock-update](check-flake-lock-update) | Validate lock updates against the owner policy | `check-flake-lock-update` | Unix |
| [color-contrast](color-contrast) | Calculate color contrast ratios | `contrast` | Unix |
| [daily-agenda](daily-agenda) | Calendar fetching, recurrence and reminders | `daily-agenda` | Unix |
| [daily-launcher](daily-launcher) | Launch workspace, notes, agenda and confirmed cleanup | `daily-workflow` | Linux desktop |
| [darwin-deployment](darwin-deployment) | macOS deployment, preflight and health | `darwin-deploy`, `darwin-preflight`, `darwin-health` | macOS |
| [discord-themed](discord-themed) | Repackaged Discord desktop client with CSS palette hook | `discord` | Linux desktop |
| [git-branches](git-branches) | Read-only branch and worktree overview | `git branches` | Unix |
| [git-cleanup](git-cleanup) | Safe cleanup of landed branches and closed-PR worktrees | `git-cleanup` | Unix |
| [github-notification-watch](github-notification-watch) | GitHub notification alerts | `github-notification-watch` | Desktop |
| [herdr-app](herdr-app) | Desktop wrapper and `.desktop` launcher for Herdr | `herdr-app` | Linux desktop |
| [herdr-notification-focus](herdr-notification-focus) | Focus the session associated with a notification | `herdr-notification-focus` | Linux desktop |
| [herdr-sleep-inhibit](herdr-sleep-inhibit) | Prevent sleep while Herdr agents are working | `herdr-agent-awake` | Linux |
| [hermes-config](hermes-config) | Export and apply Hermes configuration and routing | `hermes-export`, `hermes-declaration`, `hermes-profile`, `hermes-telegram-route` | Relay deployment |
| [import-omarchy-community](import-omarchy-community) | Import reviewed community-theme catalogue data | `import-omarchy-community` | Unix |
| [inkling-relay](inkling-relay) | OpenAI-compatible MLX inference proxy for Relay | `inkling-relay-setup`, `inkling-relay-server` | macOS (Relay) |
| [launcher-projects](launcher-projects) | Discover and open project workspaces | `launcher-projects` | Linux desktop |
| [login-theme-apply](login-theme-apply) | Publish the selected login-screen theme | `greeter-select` | NixOS system service |
| [mcp-update](mcp-update) | Resolve npm MCP release metadata and production locks | `mcp-update` | Unix |
| [memscope](memscope) | Report RAM use and proportional mapped-file memory | `memscope` | Linux |
| [newrelic-brief](newrelic-brief) | Scheduled read-only New Relic telemetry brief viewer | `newrelic-brief`, user timer | Linux desktop |
| [nix-storage-report](nix-storage-report) | Account for direct, shared and unique store space | `nix-storage-report` | Unix |
| [nm-auto-secret-agent](nm-auto-secret-agent) | Supply configured NetworkManager secrets | User secret-agent service | Linux |
| [omapager-tools](omapager-tools) | Prepare and integrate the upstream desktop panel | Build helpers and native icon module | Linux desktop |
| [opencode-adapt](opencode-adapt) | Adapt shared Markdown for OpenCode | `opencode-adapt-markdown` | Build helper |
| [panel-settings](panel-settings) | Publish calendar and weather settings | `hypr-calendar-settings`, `hypr-weather-settings` | Desktop |
| [pi-config](pi-config) | Merge Pi configuration and validate capture bus hosts | `pi-merge-auth`, `pi-merge-settings`, `pi-capture-bus-host` | Unix |
| [pi-token-report](pi-token-report) | Produce private token-usage reports from authorized captures | `pi-token-report` | Unix |
| [prompt-capture](prompt-capture) | Record opt-in LLM traffic through mitmproxy | `prompt-capture` wrapper | Unix |
| [secrets-helpers](secrets-helpers) | Read sops-nix secrets and manage TOTP seeds | `read-sops-secret`, `totp-from-sops`, `totp-sops-import` | Unix |
| [slack-session](slack-session) | Refresh an authorized Slack browser session | `slack-refresh-session` | Unix |
| [slack-themed](slack-themed) | Repackaged Slack desktop client with CSS palette hook | `slack` | Linux desktop |
| [standup-recap](standup-recap) | Fill the daily note with the previous working day via Pi | `standup-recap`, user timer | Linux desktop |
| [telegram-login](telegram-login) | Interactive Telegram session setup | `telegram-mcp-login` | Unix |
| [telegram-theme](telegram-theme) | Build reproducible `.tdesktop-theme` bundles from desktop palettes | Theme builder function | Linux desktop |
| [telegram-themed](telegram-themed) | Patched Telegram Desktop with declarative theme reload | `Telegram` | Linux desktop |
| [theme-menu](theme-menu) | Select and publish desktop themes | `theme-menu` | Linux desktop |
| [upstream-status](upstream-status) | Report pinned upstreams that trail their repositories | `upstream-status` | Unix |
| [wallpaper-cycle](wallpaper-cycle) | Select and prepare the next wallpaper | `wallpaper-cycle` | Desktop |
| [wtclean](wtclean) | Verified PR-backed worktree cleanup for HMRC repositories | `wtclean` | Unix |
| [youtube-extract](youtube-extract) | Extract metadata and subtitle text without downloading media | `youtube-extract` | Unix |

## Names and compatibility

Name programs for their job, not their language or the caller that happens to
use them. Keep cohesive product families together. A source/package rename does
not require changing a public command or service ID.

The `.#daily-launcher` package provides the `daily-workflow` command.
[repo-tools](collections/repo-tools) and
[skill-tools](collections/skill-tools) remain compatibility collections of the
individually named packages. No root service rollout is implied by a source move.

## Build rules

- Use C17 for Darwin compiler compatibility. In new and touched Meson projects
  use `c_std=c17`, `warning_level=3` and `werror=true`; for direct compiler
  calls use `-std=c17 -Wall -Wextra -Wpedantic -Werror`. Keep stdenv hardening.
- For changes to parsers, allocators, signal paths or untrusted input, run the
  program's existing fixture in a separate ASan/UBSan build (Meson:
  `-Db_sanitize=address,undefined`). Fixtures stay program-local, manual and
  noninstalled.
- Keep Rust Cargo dependencies locked.
