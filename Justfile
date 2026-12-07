set shell := ["bash", "-euo", "pipefail", "-c"]

# Show capacity and basic health for every reachable host, or one named host.
health host="":
    #!/usr/bin/env bash
    set -euo pipefail
    selected='{{ host }}'
    if [ -n "$selected" ]; then
      hosts=("$selected")
    else
      hosts=(andromeda foundation terminus relay)
    fi

    found=0
    local_host="$(hostname -s | tr '[:upper:]' '[:lower:]')"
    for host_name in "${hosts[@]}"; do
      target=""
      normalized_host="$(printf '%s' "$host_name" | tr '[:upper:]' '[:lower:]')"
      if [ "$normalized_host" = "$local_host" ]; then
        target="local"
      else
        for candidate in "$host_name.local" "$host_name.fritz.box" "$host_name"; do
          if nc -z -w 1 "$candidate" 22 </dev/null >/dev/null 2>&1; then
            target="$candidate"
            break
          fi
        done
        if [ -z "$target" ]; then
          continue
        fi

        ssh -o BatchMode=yes -o ConnectTimeout=3 -o HostKeyAlias="$host_name" \
          "$target" true </dev/null >/dev/null 2>&1 &
        probe_pid=$!
        (sleep 5; kill "$probe_pid" 2>/dev/null || true) &
        timer_pid=$!
        if wait "$probe_pid"; then
          probe_status=0
        else
          probe_status=$?
        fi
        kill "$timer_pid" 2>/dev/null || true
        wait "$timer_pid" 2>/dev/null || true
        if [ "$probe_status" -ne 0 ]; then
          continue
        fi
      fi

      found=1
      printf '\n== %s ==\n' "$host_name"
      if [ "$target" = "local" ]; then
        runner=(bash -s)
      else
        runner=(
          ssh -o BatchMode=yes -o ConnectTimeout=3 -o HostKeyAlias="$host_name"
          "$target" bash -s
        )
      fi
      "${runner[@]}" <<'REMOTE'
        uptime
        if command -v duf >/dev/null 2>&1; then
          duf --only local --output mountpoint,size,used,avail,usage
        else
          df -h
        fi
        if command -v systemctl >/dev/null 2>&1; then
          failed="$(systemctl --failed --no-legend --plain 2>/dev/null || true)"
          if [ -n "$failed" ]; then
            printf "Failed units:\n%s\n" "$failed"
          else
            echo "Failed units: none"
          fi
          scrub_timers="$(systemctl list-timers --all --no-legend --no-pager 2>/dev/null | grep 'zfs-scrub' || true)"
          if [ -n "$scrub_timers" ]; then
            printf "ZFS scrub timers:\n%s\n" "$scrub_timers"
          fi
          if systemctl cat smartd.service >/dev/null 2>&1; then
            printf "smartd: %s\n" "$(systemctl is-active smartd.service)"
          fi
        else
          echo "Failed units: not applicable (no systemd)"
        fi
        if command -v zpool >/dev/null 2>&1; then
          zpool status -x
        fi
    REMOTE
    done

    if [ "$found" -eq 0 ]; then
      echo "No requested hosts are reachable over LAN or Tailscale." >&2
      exit 69
    fi

# Run detailed Terminus ZFS and physical-disk checks (prompts for remote sudo).
terminus-health:
    #!/usr/bin/env bash
    set -euo pipefail
    local_host="$(hostname -s | tr '[:upper:]' '[:lower:]')"
    target=""
    if [ "$local_host" = "terminus" ]; then
      target="local"
    else
      for candidate in terminus.local terminus.fritz.box terminus; do
        if nc -z -w 1 "$candidate" 22 </dev/null >/dev/null 2>&1; then
          target="$candidate"
          break
        fi
      done
      target="${target:-terminus}"
    fi
    if [ "$target" = "local" ]; then
      runner=(bash -c)
    else
      runner=(ssh -t -o ConnectTimeout=5 -o HostKeyAlias=terminus "$target")
    fi
    "${runner[@]}" '
      set -euo pipefail
      duf --only local --output mountpoint,size,used,avail,usage
      systemctl list-timers --all --no-pager zfs-scrub.timer
      systemctl is-active smartd.service
      sudo zpool status tank
      mapfile -t disks < <(sudo smartctl --scan-open | awk "{print \$1}")
      if [ "${#disks[@]}" -eq 0 ]; then
        disks=(/dev/sda /dev/sdb /dev/nvme0)
      fi
      for disk in "${disks[@]}"; do
        printf "== %s ==\n" "$disk"
        sudo smartctl -H "$disk"
      done
    '

# Audit the public skill catalogue, deployment parity, and freshness markers.
audit-skills:
    nix run .#audit-skills -- --root .

# Run offline regression tests for repository scripts.
test:
    #!/usr/bin/env bash
    set -euo pipefail
    git_cleanup="$(nix build --no-link --print-out-paths .#git-cleanup)/bin/git-cleanup"
    bash tests/git-cleanup.sh "$git_cleanup"
    bash tests/hypr-session.sh

# Report pinned upstreams that trail their repositories.
status *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    direnv exec . nix run .#upstream-status -- "$@"

# Evaluate every system and home, including the public reference home.
check-configurations:
    nix run .#check-configurations -- --eval

# Evaluate the fleet and build every configuration for this machine's platform.
build-configurations:
    nix run .#check-configurations -- --build

# Build the current checkout's Darwin configurations natively on Relay.
[positional-arguments]
check-relay *ARGS:
    #!/usr/bin/env bash
    exec nix run .#check-relay -- "$@"

# Update routine inputs by default, or named inputs / --group GROUP, then validate native outputs.
[positional-arguments]
update *ARGS:
    #!/usr/bin/env bash
    exec nix run .#update -- "$@"

# Refresh caches for the named inputs, or all caches when omitted.
[positional-arguments]
refresh-dependency-hashes *INPUTS:
    #!/usr/bin/env bash
    exec nix run .#refresh-dependency-hashes -- "$@"
