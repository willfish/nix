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

From a managed host, run `just update` for a routine update. It updates the
`system` and `flakes` groups (plus MCP releases via `mcp-update`), skips
patched/hash-coupled floating sources and pinned inputs, refreshes any affected
dependency hashes, runs `nix flake check`, evaluates every system and home, and
builds native configurations with `--keep-going` without activation. If
validation fails during a routine update, pre-update lock and hash files are
restored automatically (pass `--keep-on-failure` to inspect the failure in
place). Run `just build-configurations` (or `just check-relay`) on the other
platform before fleet-wide deployment. Use `just status` to check upstream drift
without updating, and `just update --list` to inspect input groups.

To bump a held-back patched input, refresh its dependency caches, and keep the
updated lock on disk if a patch needs rebasing:

```bash
just update opencode-source
```

See [flake input policy](flake-input-policy.md) for update groups, independent
pins, and validation commands. Git source revisions and their `narHash` belong
in `flake.lock`. The
[hash refresher](../scripts/refresh-dependency-hashes.sh) updates the known local
dependency caches for the current lock (`opencode` on Linux and Darwin,
`pi-mcp-adapter`, `slack-mcp-server`, `mcp-dap-server`, and `ttfx` on Linux).
Review the lockfile and derivation diffs, resolve any failed patches or
cross-platform hash mismatches, then build and activate the affected outputs.

## Before a major Immich upgrade on Terminus

Record the current NixOS generation, take a PostgreSQL logical backup and preserve the matching media. Restore the backup to a separate database and verify the extensions required by the new Immich version before switching. Rolling back NixOS does not undo a database migration. After switching, check login, retrieve an existing photo and test a disposable upload before resuming imports.

## Storage retention

After a NixOS system switch, all three Linux hosts use these limits:

- Weekly root `nh clean all --keep-since 7d --keep 3` retains at least three
  generations per profile and those from the last seven days. The scheduled
  nh package also preserves each profile's selected generation, including an
  older rollback, through a local fix for nh 4.4.2. The pinned nh
  scans standard XDG user profiles for UIDs 1000–1099, including William's
  UID 1000 on these hosts.
- Nix starts automatic store GC below 10 GiB free and aims for 30 GiB.
  Referenced store paths remain protected; these thresholds cannot guarantee
  free space when live closures occupy the disk.
- systemd-boot retains five configurations. Persistent journals have a
  500 MiB budget and 14-day maximum retention.
- Workstations run weekly Docker pruning with an age filter of seven days.
  Tagged images, including Local AI, and volumes are retained. Eligible stopped
  containers, unused networks, dangling images and build cache can be removed.
- Terminus expires binary-cache GC roots after seven days, daily and before
  weekly Nix cleanup. Btrfs compression applies to new writes on `/`, `/home`
  and `/nix`; it does not retroactively compress existing store files.

Home Manager activation alone does not enable these system policies.
Terminus's home disables the `features.networkCapture` package group; other
hosts retain the existing tools.

### Inspect before removing old roots or data

Use `scripts/nix-storage-costs` to compare active closures. Profile generations
share store paths, so adding their closure sizes overstates reclaimable space.
Inspect `nix-store --gc --print-roots`, `git worktree list`, `docker system df`,
and candidate directory sizes before deciding what to remove.

An old `.direnv` directory, worktree backup, model directory, or media-import
directory is not sufficient evidence that its contents are unused. Confirm
worktree registration, active jobs and rollback needs before deleting an exact
candidate. Keep Docker volumes and model data separate from routine cache
cleanup. Btrfs defragmentation and ZFS dataset changes require a separate
maintenance decision, including the impact on snapshots and free space.
