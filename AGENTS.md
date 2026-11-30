# .dotfiles

William's flake-based NixOS/Home Manager repo. Follow `home/config/llm/AGENTS.md` plus these rules. Prefer focused changes.

## Layout and hosts

- Andromeda: Thelio Major Threadripper desktop, main workstation.
- Foundation: Framework 13 AMD AI-300 Series laptop.
- Terminus: Beelink NAS/headless host.
- Relay: headless Apple Silicon Mac mini.
- Start at `flake.nix` and `flake/machines.nix`, then open `machines/<host>/system.nix` or `home.nix`. Owner homes are `william@<host>`; `machines/public-laptop/home.nix` is the public reference home.
- Shared modules live in `modules/system/`, `modules/home/` and `modules/shared/`. Owner-only Home Manager wiring starts at `modules/home/owner.nix`. Fish is primary.
- `programs/`: owned source, colocated `default.nix` packages and manual local checks. `packages/` holds upstream package definitions. Consume repo packages via `pkgs.local` from `flake/overlay.nix`.
- `home/config/`: static config and scripts. Start desktop configuration changes in `modules/home/desktop/`.
- `home/config/llm/`: canonical shared AGENTS, `skills/`, `guides/`, `process-skills/`, `references/`; deployed via Home Manager.
- `~/Repositories/nixpkgs` is ONLY for overlaid packages (e.g. variety). Pi uses the upstream `pi-source` derivation. Claude Code uses `llm-agents.nix`; OpenCode and Antigravity CLI are packaged under `packages/`. Local tools include mux.

## Development

The dev shell installs commit checks. Pushes do not build NixOS or Home Manager configurations. See `docs/nixos-host-operations.md` and `docs/headless-darwin.md` for deployment and recovery.

Use `hmswitch` for Home Manager activation. After module changes, build the selected host, activate and verify before committing, subject to authorization. Verify added packages exist in inputs/nixpkgs. Never commit secrets/private data.

Brave debugging is configured in `modules/home/desktop/browser.nix` on port 9222; probe `/json/version`. Use browser MCP first, prefer evaluate_script to snapshots for extraction. For GitHub use MCP first, then gh rather than scraping.

Finish `~/.dotfiles` work before you stop: commit on master, run `hmswitch`, then push. Do this even when the session cwd is another repository. The same finish line is in `home/config/llm/AGENTS.md`, which every agent already has. Leaving the tree dirty, or waiting to be asked, is not done. Skip only when the user explicitly said not to commit, switch, or push.

NEVER USE BRANCHES UNLESS EXPLICITLY INSTRUCTED

Use C, rust, bash or typescript (in absolutely necessary)
