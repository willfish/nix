---
name: local-dev-environment
description: Local machine and dotfiles context. Use for Will's dotfiles, Nix/Home Manager, direnv, Brave debugging, or machine-specific assumptions.
---

# Local Dev Environment

Use this for machine-specific workflow details.

When changing harness instructions, tools, extensions, skill discovery or payload budgets, read `~/.agents/guides/harness-cost.md`. Ordinary project tasks do not require it.

Key facts:
- Dotfiles repo: `~/.dotfiles`.
- Start at `~/.dotfiles/flake.nix` and `flake/machines.nix` for flake outputs.
- Open `machines/<host>/home.nix` or `machines/<host>/system.nix` and follow its imports into `modules/home/` or `modules/system/` for packages and program configuration.
- The public `laptop` reference home starts at `machines/public-laptop/home.nix`.
- Projects generally use Nix plus direnv for dependencies and services.
- For project commands, prefer `direnv exec <project-path> <command>` or run from the project after direnv activation.
- Do not assume services are stopped just because a connection fails; the project environment may not be activated.
- Brave remote debugging is expected on `http://127.0.0.1:9222` when Brave is running.

**Home attribute:** Use `william@andromeda`, `william@foundation`, `william@terminus`, or `william@relay` for the corresponding machine. Run these examples from `~/.dotfiles` inside its direnv environment. Prefer `hmswitch` for activation. On Relay, it deploys the paired Darwin system and home after the initial handover; follow `~/.dotfiles/docs/headless-darwin.md`.

```sh
nix eval '.#homeConfigurations' --apply 'builtins.attrNames'

# Linux example (Andromeda):
nix build --no-link '.#homeConfigurations."william@andromeda".activationPackage'
nh home switch . --configuration william@andromeda

# Build only, on Relay:
nix build --no-link '.#homeConfigurations."william@relay".activationPackage'
```

For direct Linux activation with `nh home switch`, pass the flake path and Home Manager attribute separately as shown above.

Read each project's environment and runbook for its local service ports.
