# Flake input policy

## Update groups

Every top-level input in `flake.nix` is classified in
[flake/input-groups.nix](../flake/input-groups.nix). `nix flake check` rejects
unclassified or duplicated inputs. Run `just update --list` to inspect the live
membership of each group.

| Group | Included in `just update`? | Policy | Validation |
| --- | --- | --- | --- |
| `system` (`nixpkgs`, `nixpkgs-unstable`, `home-manager`, `nix-darwin`, Nix infra) | Yes (default `routine` set) | Move release branches together; Home Manager and Darwin follow the host `nixpkgs` input. `nixpkgs-unstable` supplies selected tools, Tailscale, `bun` for OpenCode, and Terminus's Immich packages (follow the Immich backup procedure before activation). | Evaluate the fleet; build Linux configurations on Linux and Relay on Darwin. Automatically rolls back lock/hash edits if validation fails. |
| `flakes` (private integrations, self-contained flakes, unpatched assets, `brave-search-release`) | Yes (default `routine` set) | Follow host `nixpkgs` where configured; preserve independent graphs for `pilot-reviews`, `tor-mcp`, and `herdr`. `brave-search-release` updates through `mcp-update`, never raw `nix flake update`. | Build consuming packages and configurations. Automatically rolls back lock/hash edits if validation fails. |
| `patched` (floating sources with local `.patch` files, `substituteInPlace` hooks, or manual dependency hashes) | No (held back) | Move deliberately one input at a time (`just update <input>`) or via `just update --group patched`. Keeps updated lock/hash files on failure so patches can be rebased directly. | Refresh affected dependency hashes, rebase any rejected patches, and build consuming configurations. |
| `pinned` (fixed commits and release tags in `flake.nix`) | No (rejected by `just update`) | Edit the commit or tag in `flake.nix` deliberately after reviewing compatibility with local patches and runtime requirements. | Build affected packages and configurations; manually check the affected application. |

Do not add blanket `follows` overrides to independent application flakes solely
to reduce lockfile size. Sharing nixpkgs is appropriate when the application is
known to support the host toolchain and does not require its upstream store
paths for cache reuse.

## Existing exceptions

- `hermes-agent` uses a fixed revision. Change it only after checking the local
  Hermes packaging and configuration against the new revision.
- `mcp-remote-go-source` is pinned to the newest commit that builds with NixOS
  26.05's Go 1.26 (upstream HEAD requires Go 1.27). Move it back to floating
  once the host channel supplies Go 1.27.
- Both NixOS and Home Manager consume a locally patched `nh` 4.4.2 via
  `flake/overlay.nix` that preserves the selected profile generation during
  rollback. Remove the patch when the upstream package passes the included
  old-selected-generation regression.
- `agent-browser-source` and `hex` use release tags. Upgrade them deliberately,
  including their local wrappers and configuration.
- `omarchy-greeter` retains the SDDM and Plymouth assets from before upstream's
  move to greetd. Remove the pin only when those assets are replaced locally.
- Hex overrides its Rust compiler with the unstable toolchain because its
  parser needs Rust 1.97 or newer. Remove the override when the host channel
  supplies a sufficient compiler and the Hex build succeeds with it.
- `brave-search-release` is a release selector. `mcp-update` resolves it to an
  immutable URL in the lockfile. A targeted flake update does not run the broad
  MCP release refresher.

## Commands

```bash
# Routine safe update (system + flakes + MCP releases), rolling back on failure.
just update

# Inspect every input's group assignment.
just update --list

# Update a single input (including held-back patched sources) and keep files on failure for rebasing.
just update opencode-source

# Update a specific group (routine, system, flakes, patched, or all).
just update --group system
just update --group patched

# Evaluate every system and home without building their closures.
nix run .#check-configurations

# Refresh the caches affected by these inputs using the current lock.
just refresh-dependency-hashes opencode-source pi-mcp-adapter-source

# Evaluate everything, then build all configurations for the native platform.
just build-configurations

# Run the repository's formatting and static checks.
direnv exec . nix flake check
```

Run native builds on both Linux and Darwin before deploying a fleet-wide
update. Evaluation on Linux covers Relay's configuration construction but
does not prove that its Darwin packages build or its services run.
Builds do not activate configurations. Use the existing host deployment
procedures after reviewing the lockfile, dependency hashes, and patch changes.
