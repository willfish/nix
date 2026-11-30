# Relay operations

Relay's nix-darwin system pins the exact Home Manager generation its jobs
expect. Deploy them as a pair: a standalone home update fails the
matching-generation check. See the [system](../machines/relay/system.nix) and
[home](../machines/relay/home.nix) entry points for service configuration.

## Validate from Linux

From the dotfiles checkout, run:

```bash
direnv exec . nix run .#check-relay
```

The command transfers Nix's current source snapshot over SSH to
`william@relay.fritz.box`, runs the native flake check, evaluates the fleet and
builds the Darwin configurations. Tracked edits are included; add new files to
Git before validating them. An optional SSH target overrides the default.
Relay needs its existing SSH access to the pinned private inputs.

The temporary source directory is removed afterwards. Validation does not
update Relay's checkout, switch its profiles or activate services.

## Deploy the pair

Connect over native LAN SSH with `ssh william@relay.fritz.box`. Keep a second
session or local console available for recovery; switching Tailscale can
interrupt overlay access. Run from `~/.dotfiles` on Relay:

```bash
hmswitch --dry
hmswitch --ask
```

The dry run builds the pair without activating it. The switch runs
`darwin-deploy` through sudo if needed, then activates the home pinned by that
system. A failed system deployment stops before home activation.

Before deploying to a host with unmanaged predecessor jobs, save the existing
system and home references and job definitions in a protected directory outside
the checkout. Use the built target's read-only preflight:

```bash
system=$(direnv exec . nix build --no-link --print-out-paths .#darwinConfigurations.relay.system)
sudo "$system/sw/bin/darwin-preflight" --target "$system"
```

Resolve any legacy job or secret-path conflict before switching. Confirm
`darwin-health` and test SSH and the services you changed before logging out.

## Prepare Inkling

Mount the Expansion model SSD. On Relay, run setup as `william` from the
home pinned by the built system above, before activating that pair:

```bash
"$(cat "$system/etc/dotfiles/home-generation")/home-path/bin/inkling-relay-setup"
```

Allow about 16 GB if model files need downloading. Stop Inkling before
rebuilding its existing runtime environment. After `hmswitch`, look for
`Inkling ready` in `/var/log/dotfiles/strata.log` and verify an authenticated
request to the inference service.

## Recover a failed switch

Read the `generations.json` saved under the recovery path reported by
`darwin-deploy` in `/var/db/dotfiles/rollouts/`. On failure the helper may
restore the system profile pointer; jobs or `/etc` may already have changed.
Set `system` to the known-good `previousActive` store path from that record.
Restore the system first, then activate the home pinned by that exact target
as `william`:

```bash
sudo "$system/sw/bin/darwin-preflight" --target "$system"
sudo "$system/sw/bin/darwin-deploy" "$system" &&
  "$(cat "$system/etc/dotfiles/home-generation")/activate"
```

Keep native SSH open and verify `darwin-health` and the affected services before
disconnecting.

If this was the first nix-darwin deployment, use the saved native job definitions
and prior home for recovery. Stop replacement jobs before restoring unmanaged
Hermes or Tailscale jobs so two instances never compete.

## Storage maintenance

Determinate owns the Nix daemon and its maintenance configuration. Check its
effective policy before introducing a separate GC job. NixOS's weekly
`nh-clean` settings do not apply to Relay.

Inspect old home generations and `/var/db/dotfiles/rollouts/` together with the
paired system generation before pruning. Keep the records and store paths
needed for the selected rollback target. The Strata checkout and model data
remain explicit rollback assets until Inkling's rollback requirement is retired.

Relay omits the document-tool module. Use an ephemeral TeX/Pandoc environment
for occasional document builds; coding agents, Docker and AI rollback helpers
remain part of its home.
