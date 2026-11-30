{
  config,
  lib,
  pkgs,
  ...
}:
let
  credentials =
    config.sops.secrets.GOOGLE_CALENDAR_ICAL.path
      or "${config.xdg.configHome}/sops-nix/secrets/GOOGLE_CALENDAR_ICAL";
  package = pkgs.writeShellApplication {
    name = "daily-agenda";
    text = ''
      export DAILY_CALENDAR_CREDENTIALS=''${DAILY_CALENDAR_CREDENTIALS:-${lib.escapeShellArg credentials}}
      exec ${pkgs.local.daily-agenda}/bin/daily-agenda "$@"
    '';
  };
in
{
  _module.args.dailyAgenda = { inherit package credentials; };
  home.packages = [ package ];
}
