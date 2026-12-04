# Keep the newest production tariff dumps on Terminus, and restore one into a
# local database with refresh_db. No model takes part: the job calls the AWS
# access portal service directly for read-only credentials.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  enabled = config.features.desktop && config.features.work;
  terminus = builtins.readFile ../../../home/config/tariff-dumps/terminus.sh;

  sync = pkgs.writeShellApplication {
    name = "tariff-dump-sync";
    runtimeInputs = [
      pkgs.awscli2
      pkgs.jq
      pkgs.openssh
    ];
    text = ''
      # The portal service runs totp-from-sops from the profile.
      export PATH="$PATH:${config.home.profileDirectory}/bin"
    ''
    + terminus
    + builtins.readFile ../../../home/config/tariff-dumps/sync.sh;
  };

  refresh = pkgs.writeShellApplication {
    name = "refresh_db";
    runtimeInputs = [
      pkgs.gzip
      pkgs.openssh
      pkgs.postgresql_18
      pkgs.util-linux
    ];
    text = terminus + builtins.readFile ../../../home/config/tariff-dumps/refresh-db.sh;
  };
in
lib.mkIf enabled {
  home.packages = [
    sync
    refresh
  ];

  systemd.user.services.tariff-dump-sync = {
    Unit = {
      Description = "Copy the newest production tariff dump to Terminus";
      # A switch must not restart a copy that is in progress.
      X-RestartIfChanged = false;
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${sync}/bin/tariff-dump-sync";
      UMask = "0077";
      TimeoutStartSec = "2h";
    };
  };
  # The dump lands at about 23:30 UTC. The later runs cover a machine that was
  # off. A run stops early when Terminus already has the newest dump.
  systemd.user.timers.tariff-dump-sync = {
    Unit.Description = "Copy the production tariff dump to Terminus each day";
    Timer = {
      OnCalendar = [
        "*-*-* 07:30:00 Europe/London"
        "*-*-* 12:30:00 Europe/London"
        "*-*-* 17:30:00 Europe/London"
      ];
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
