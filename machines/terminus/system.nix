{
  config,
  lib,
  pkgs,
  immichPkgs,
  ...
}:

let
  # Forced command for the dedicated cache-push key: import store paths and
  # GC-root them, nothing else. Every path argument is strictly validated
  # before use; the key gets no shell, pty, or forwarding.
  cachePushRestrict = pkgs.writeShellScript "cache-push-restrict" ''
    set -efu

    nix_store="${config.nix.package}/bin/nix-store"
    roots=/nix/var/nix/gcroots/cache

    valid_path() {
      printf '%s' "$1" | ${pkgs.gnugrep}/bin/grep -qE '^/nix/store/[0-9a-z]{32}-[A-Za-z0-9+._?=-]+$'
    }

    case "''${SSH_ORIGINAL_COMMAND:-}" in
      missing)
        while IFS= read -r path; do
          valid_path "$path" || exit 64
          [ -e "$path" ] || printf '%s\n' "$path"
        done
        ;;
      import)
        exec "$nix_store" --import
        ;;
      root\ *)
        for path in ''${SSH_ORIGINAL_COMMAND#root }; do
          valid_path "$path" || exit 64
          link="$roots/$(basename "$path")"
          rm -f "$link"
          "$nix_store" --add-root "$link" --realise "$path" >/dev/null
        done
        ;;
      *)
        echo "cache-push-restrict: unsupported command" >&2
        exit 64
        ;;
    esac
  '';
in
{
  system.stateVersion = "26.05";
  imports = [
    ../../modules/system/linux-server.nix
    ./hardware.nix
    ./media-http.nix
    ./storage.nix
  ];

  networking.hostName = "terminus";
  networking.hostId = "bd2a3a9a";

  boot.kernelPackages = pkgs.linuxPackages;
  boot.supportedFilesystems = [ "zfs" ];

  fileSystems."/".options = [ "compress=zstd" ];
  fileSystems."/home".options = [ "compress=zstd" ];
  fileSystems."/nix".options = [ "compress=zstd" ];

  services.pi-agent-bus = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 7420;
    operatorAccess = "tailnet";
    tokenFile = config.sops.secrets.PI_AGENT_BUS_TOKEN.path;
  };

  # Activation-script installations finish before service activation; only the
  # systemd installation mode provides this unit. Keep the global port closed.
  systemd.services.pi-agent-bus = lib.mkIf config.sops.useSystemdActivation {
    after = [ "sops-install-secrets.service" ];
    requires = [ "sops-install-secrets.service" ];
  };

  services.pilot-hub = {
    enable = true;
    profile = "board_only";
    listenAddress = "0.0.0.0";
    port = 7421;
    operatorAccess = "tailnet";
    operatorInterface = "tailscale0";
    instanceName = "terminus";
    tokenFile = config.sops.secrets.PILOT_TOKEN.path;
    triage = {
      enable = true;
      provider = "relay";
      endpoint = "http://relay.fritz.box:8081";
      model = "inkling-2-mini";
      reasoningEffort = "low";
      apiKeyFile = config.sops.secrets.LOCAL_LLM_RELAY_API_KEY.path;
    };
    sources = {
      gmail = {
        enable = true;
        account = "personal";
        selfEmail = "william.michael.fish@gmail.com";
        credentialFile = config.sops.secrets.GMAIL_APP_PASSWORD.path;
        intervalSec = 120;
      };
      slack = {
        enable = true;
        account = "trade-tariff";
        workspaceName = "Trade Tariff";
        credentialFile = config.sops.secrets.SLACK_XOXC.path;
        cookieDFile = config.sops.secrets.SLACK_COOKIE_D.path;
        teamIdFile = config.sops.secrets.SLACK_TEAM_ID.path;
        intervalSec = 60;
      };
    };
  };

  systemd.services.pilot-hub = lib.mkIf config.sops.useSystemdActivation {
    after = [ "sops-install-secrets.service" ];
    requires = [ "sops-install-secrets.service" ];
  };

  # Binary cache of this host's store. Bound to loopback and fronted by Caddy
  # over PQ TLS 1.3 (X25519MLKEM768) on the tailnet. Priority 30 beats
  # cache.nixos.org (40). Populated by the post-build-hook on every NixOS host
  # and by scripts/cache-push for one-off pushes.
  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [ config.sops.secrets.TERMINUS_CACHE_SIGNING_KEY.path ];
    settings = {
      bind = "127.0.0.1:5000";
      priority = 30;
    };
  };

  # Allow Caddy to fetch automatic Tailscale HTTPS certs for terminus.taile09696.ts.net.
  services.tailscale.permitCertUid = "caddy";

  # Terminate TLS 1.3 (X25519MLKEM768 via Go stdlib) in front of tailnet HTTP services
  # while Tailscale's WireGuard data plane still uses classical X25519.
  services.caddy = {
    enable = true;
    virtualHosts = {
      "terminus.taile09696.ts.net:5443".extraConfig = ''
        reverse_proxy 127.0.0.1:5000
      '';
      "terminus.taile09696.ts.net:2284".extraConfig = ''
        reverse_proxy 127.0.0.1:2283
      '';
      "terminus.taile09696.ts.net:13379".extraConfig = ''
        reverse_proxy 127.0.0.1:13378
      '';
      "terminus.taile09696.ts.net:8443".extraConfig = ''
        reverse_proxy 127.0.0.1:8085
      '';
    };
  };

  systemd.services.harmonia = lib.mkIf config.sops.useSystemdActivation {
    after = [ "sops-install-secrets.service" ];
    requires = [ "sops-install-secrets.service" ];
  };

  # cache-push runs as william over SSH; let that user manage cache GC roots.
  systemd.tmpfiles.rules = [ "d /nix/var/nix/gcroots/cache 0755 william users - -" ];

  # Dedicated identity for the post-build-hook pushers on every NixOS host.
  # Revoke by removing this line; rotate by replacing the key in nix-config.
  users.users.william.openssh.authorizedKeys.keys = [
    ''command="${cachePushRestrict}",no-pty,no-agent-forwarding,no-port-forwarding,no-X11-forwarding ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAy+ZJoF3FQLVKifOXM6yVjExaPcwD3UuO26+Lv8lGscpzRSGZqiSzjhMrLirFlLDObAaC6+k4WIy3jHC7cuHPUo3d16raRa5txg9il+F7X3XphQsW853fJwmq8T4rddMDI1M8vTZLFiSblGrh3QC14mwZrU5KD+81xVcJMocfVw0zn7MDQeiU5FeFKVwQG8Yzr0ChXSwDSpj0ycoQpRRWy+ruaIhPlJgkOTIVY1nIULdsoVybGGhkkTjKttNH/zGMAyx0031JPoVxpYky3rSJWHcZAYWpyI2oQ1V20SM2MDkrIquGdMOPxiIcF5muOcPOXVeATu4crMH6w6jk8l44o4ke1/SToAm1Uc6X2zdrIcQMb2SbqJ7q/TXKFZOAERDJM1dH8wo/r2XLGbytCvC6HhhlzLYgo/7EYOTJ572Ze+CHYj3Y3BIsjvW4ebCCPoelLqUyry0FwfZB2v4xtcpgDgOeHSG336klxlxEbctmXrcaA8y6QwG1ajaMwvDvpm3bR91qTy77zB8h9JqT4mTi8hgIsf+npPGO8lQyaGa5+onXqSiVcrXuMPGNhqlMXLymLUhvqoKWWt3GJqpa21U9yvnSAOY0GkODcAe4V2bKzBDXeDq3gPFF2jD4VuJpZfnIStJgN9/inVyF4ol0LJjg3DgDXpkQmbKWuJmgEwaIKuwfMTB7sLCjgqWo2D+4X4TxORNaThN7z1Sf98mPuOnoUjbMhTE4li6iqT5U9nkUz74kc1Xz8noBLzRAJQUt1371BmB9zdvlGKx550DVB3wUTuw0I2SvKwHEHo1YGFN7CCs1C4WZ5Z4D9UfAVPGUif4+7YW+slOgTvZBazhAEuotxkpZZKDh4yPSpHLGqrRKLoNVp4KG/t0uC/eIYTGG2YFRc7SkN/GxDZG3tIgeLNio9fCrDZsSHkR8SxrLQtdoN/HfqNzIlFidGxk16O1jvI1Y9tFSMWg13mOCJlv7ljqJJi+Jmewv8j86/rQyrTR4LVz2ehCc+uqMsYigbBJzGuxeZrni5l0lFjgMqS/DVNeZ+S2KhXcG5a/H5eqsuIjn2HgB1vobwoXTht1zymY6vUjud1g3uih8vX5Wu8PhD3zqxypbqhHvLk8Mxd0zCIze+D0fLgD92yCUzE70yaVmDm9c6M2jPQ5D6xOJ12fdKZWIh9fFLMXf0c03jlHMxFagVBaf+E2vkueIqPwIMKBJrVE1juBfAbFXfTxiXV9rXkmJidOQT2Qbh3JmRuR/QhWLkitFp5YStS7XQSVilyH3MGBtwhopXfUWWlD9F7dgzdGHH+jCBDH5dJY6PRK5NU2zvpESrqC2UKuslrH0ARWzMdsFXJy25+B7/V7T9RayUSSH+AT1P9s6RLUAVZRABb3NSIVKBKNjWubdm6WMMBFaocSXsBzSxYB6flctyl4S47TLzNGwZiqheoMGR2mx52uV1qFqgK4cM59E0k+j+/iUgSUlRGW7B9slkDkor8Zm8HsXWnnpNEzNKKX9TJUnUIpVwqN8LHvBE/kMBtB+8EDjDYHeNuNZdqXZ1A44FXvzSSJJ5M+DwzZBCPpc6h/kwrlxveW6ZzI17XM/BWEO8PWb4wZqIllAvYUDqTwSkyfvedBPjJ12UkUE5Qs1jSmyoJK81oAcnSf+tfjDgbUCVuUs5/zdvjkHt4j/hc1XZ6o6BuQ4E2760DhVJN9iv8j4lmNLpoN3ohD/TtrfpgVxupW9/xfW1M1nKmtqg5wuld5ZqUsFrfS8Unmu9CeFU3TxprYLJMwz2nNELtl+Nj70vmPGhjQr cache-push-pq''
  ];

  # Run expiry before store GC even when both persistent timers catch up at boot.
  systemd.services.nh-clean = {
    requires = [ "cache-gcroot-prune.service" ];
    after = [ "cache-gcroot-prune.service" ];
  };
  systemd.services.cache-gcroot-prune = {
    description = "Expire binary-cache GC roots";
    serviceConfig.Type = "oneshot";
    script = ''
      if [ -d /nix/var/nix/gcroots/cache ]; then
        ${pkgs.findutils}/bin/find /nix/var/nix/gcroots/cache -mindepth 1 -type l ! -newermt '168 hours ago' -delete
      fi
    '';
  };
  systemd.timers.cache-gcroot-prune = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
    };
  };

  services.immich = {
    enable = true;
    # The release-channel Immich 2 package is insecure. Keep the system and
    # PostgreSQL on the release channel, with the server/ML pair from the
    # existing locked unstable input. See the migration gate in host operations.
    package = immichPkgs.immich;
    host = "127.0.0.1";
    port = 2283;
    openFirewall = false;
    mediaLocation = "/srv/media/immich";
  };

  # Match Immich's upstream launcher: its optional Gunicorn admin socket is unused.
  # The service account deliberately has no writable home for the default socket.
  systemd.services.immich-machine-learning.environment.GUNICORN_CMD_ARGS = "--no-control-socket";

  # Self-hosted audiobook/podcast server (ShelfPlayer + Tailscale PQ HTTPS via Caddy).
  # NixOS 26.05 provides 2.36.0, whose JWT refresh grace window keeps iOS
  # sessions alive through app suspend and network handoff.
  # Library lives on tank/media; point the first web-UI library at /srv/media/audiobooks.
  services.audiobookshelf = {
    enable = true;
    host = "127.0.0.1";
    port = 13378; # bound to loopback; fronted by Caddy on :13379 over Tailscale HTTPS
    openFirewall = false;
  };

  # Allow the service user to read the shared media tree (mode 0755, group users).
  users.users.audiobookshelf.extraGroups = [ "users" ];

}
