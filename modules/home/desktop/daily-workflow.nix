{
  config,
  dailyAgenda,
  lib,
  pkgs,
  ...
}:
{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "daily-workflow";
      runtimeInputs = [
        pkgs.systemd
        pkgs.ghostty
        pkgs.fish
        dailyAgenda.package
      ];
      text = ''
        export PATH=${lib.escapeShellArg "${config.home.profileDirectory}/bin"}:"$PATH"
        exec ${pkgs.local.daily-launcher}/bin/daily-workflow "$@"
      '';
    })
  ];
}
