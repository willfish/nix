# Flake input policy

## Update groups

| Group | Policy | Validation |
| --- | --- | --- |
| `nixpkgs`, `home-manager`, `nix-darwin` | Move release branches together. Home Manager and Darwin follow the host nixpkgs input. | Evaluate the fleet; build Linux configurations on Linux and Relay on Darwin. |
| `brave-nixpkgs` | Independent browser pin on the release branch, allowing browser fixes without moving the host channel. | Build `brave` and consuming desktop homes. |
| `nixpkgs-unstable` | Supplies selected tools, Tailscale, and Terminus's Immich packages. | Build consuming homes and all Linux systems. For Immich, follow the backup and migration procedure before activation. |
| Private integrations and application flakes | Follow host nixpkgs where already configured. Preserve independent dependency graphs for `pilot-reviews` and `tor-mcp`, whose runtimes are tested upstream. Preserve Herdr's upstream graph for binary-cache compatibility. | Build affected packages and consuming configurations. |
| `*-source` and other non-flake assets | Keep source revisions and content hashes in `flake.lock`; refresh local dependency hashes when source changes. | Build the affected package and consuming homes. |
| Fixed revisions and release tags | Move deliberately after reviewing compatibility with local patches and runtime requirements. | Build affected packages and configurations; manually check the affected application. |

Do not add blanket `follows` overrides to independent application flakes solely
to reduce lockfile size. Sharing nixpkgs is appropriate when the application is
known to support the host toolchain and does not require its upstream store
paths for cache reuse.

## Existing exceptions

- `hermes-agent` uses a fixed revision. Change it only after checking the local
  Hermes packaging and configuration against the new revision.
- Scheduled Linux cleanup uses a locally patched nh 4.4.2 that preserves the
  selected profile generation during rollback. Remove the patch when the
  upstream package passes the included old-selected-generation regression.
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
# Update one input, refresh its dependency cache, and validate.
just update opencode-source

# Refresh every input and MCP release, then validate.
just update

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
