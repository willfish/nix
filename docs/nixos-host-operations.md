# NixOS host operations

Run these commands from `~/.dotfiles` on the target NixOS host. Owner builds
require access to the pinned private inputs. For Relay, use the
[paired macOS deployment](headless-darwin.md).

## Build and switch

Build without activation. Replace `foundation` with the target host.

```bash
direnv exec . nix build --no-link .#nixosConfigurations.foundation.config.system.build.toplevel
direnv exec . nix build --no-link '.#homeConfigurations."william@foundation".activationPackage'
```

On the target host, test the system generation without changing the boot
default. After checking SSH and the host's critical services, make it persistent.
Activate Home Manager separately if it changed.

```bash
nh os test .
nh os switch .
hmswitch
```

## Roll back NixOS

If a generation cannot boot, choose an earlier one from the systemd-boot menu.
On a running host, list the registered generations and switch to a known-good
one. Replace `123` with its generation number.

```bash
sudo nix-env --list-generations --profile /nix/var/nix/profiles/system
generation=123
sudo "/nix/var/nix/profiles/system-${generation}-link/bin/switch-to-configuration" switch
```

Verify SSH, Tailscale and critical services after rollback. A system generation
rollback does not undo application data changes such as Immich database
migrations; recover the matching database backup if the old version requires it.

## Terminus: ZFS and disks

Use `just health terminus` for a routine report and `just terminus-health` for
pool, disk and scrub details. The latter may prompt for remote sudo.
On the home LAN, use native SSH if the Tailscale route is unavailable:

```bash
ssh -t terminus.fritz.box \
  'sudo zpool status -P tank; systemctl --failed; systemctl is-active immich-server audiobookshelf'
```

Take that reading before and after a system switch. A healthy pool is `ONLINE`,
with a successful last scrub and `No known data errors`. SMART health summaries
should report `PASSED` or `OK`. For recent warnings, inspect service logs:

```bash
journalctl -u smartd --since "30 days ago" --no-pager
journalctl -u zfs-scrub.service --since "90 days ago" --no-pager
```

## Update inputs and dependency hashes

From a managed host, run `just update` for a full update. It refreshes
`flake.lock`, MCP releases and known dependency hashes, evaluates every system
and home, then builds all configurations for the native platform without
activation. Run `just build-configurations` on the other platform before
fleet-wide deployment. Use `just status` to check upstream drift without updating.

To bump one flake input, refresh dependency hashes, and validate:

```bash
just update opencode-source
```

See [flake input policy](flake-input-policy.md) for update groups, independent
pins, and validation commands. Git source revisions and their `narHash` belong
in `flake.lock`. The
[hash refresher](../scripts/refresh-dependency-hashes.sh) updates the known local
dependency caches for the current lock, including OpenCode's Bun cache on
x86_64 Linux. Review the lockfile and derivation diffs, resolve any failed
patches or other hash mismatches, then build and activate the affected outputs.

## Before a major Immich upgrade on Terminus

Record the current NixOS generation, take a PostgreSQL logical backup and preserve the matching media. Restore the backup to a separate database and verify the extensions required by the new Immich version before switching. Rolling back NixOS does not undo a database migration. After switching, check login, retrieve an existing photo and test a disposable upload before resuming imports.
