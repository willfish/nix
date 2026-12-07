{ lib, pkgs }:
remoteCommand: ''
  #!${pkgs.bash}/bin/bash
  set -euo pipefail

  ssh_opts=(
    -T
    -o BatchMode=yes
    -o ConnectTimeout=10
    -o ServerAliveInterval=30
    -o ServerAliveCountMax=3
  )
  nc_bin=${if pkgs.stdenv.isLinux then "${pkgs.netcat-openbsd}/bin/nc" else "/usr/bin/nc"}
  for candidate in terminus.local terminus.fritz.box terminus; do
    if "$nc_bin" -z -w 1 "$candidate" 22 </dev/null >/dev/null 2>&1; then
      if [ "$candidate" != terminus ]; then
        ssh_opts+=(-o HostKeyAlias=terminus)
      fi
      exec ${pkgs.openssh}/bin/ssh "''${ssh_opts[@]}" "william@$candidate" ${lib.escapeShellArg remoteCommand}
    fi
  done

  echo "terminus is unreachable over LAN (terminus.local, terminus.fritz.box) and Tailscale (terminus)" >&2
  exit 1
''
