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
  agenda = pkgs.writeShellApplication {
    name = "daily-agenda";
    text = ''
      export DAILY_CALENDAR_CREDENTIALS=''${DAILY_CALENDAR_CREDENTIALS:-${lib.escapeShellArg credentials}}
      exec ${pkgs.local.daily-agenda}/bin/daily-agenda "$@"
    '';
  };
  launcher = pkgs.writeShellApplication {
    name = "daily-workflow";
    runtimeInputs = [
      pkgs.systemd
      pkgs.ghostty
      pkgs.fish
      agenda
    ];
    text = ''
      export PATH=${lib.escapeShellArg "${config.home.profileDirectory}/bin"}:"$PATH"
      exec ${pkgs.local.daily-launcher}/bin/daily-workflow "$@"
    '';
  };
  recapPackage = pkgs.local.standup-recap;
  # Pi and the MCP wrappers live in ~/.local/bin and the profile, which a
  # systemd user unit does not inherit.
  recap = pkgs.writeShellApplication {
    name = "standup-recap";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
    ];
    text = ''
      export PATH="$HOME/.local/bin:${config.home.profileDirectory}/bin:$PATH:/run/current-system/sw/bin"
      exec ${recapPackage}/bin/standup-recap "$@"
    '';
  };
in
{
  config = lib.mkMerge [
    { home.packages = [ agenda ] ++ lib.optional config.features.desktop launcher; }
    (lib.mkIf config.features.work {
      home.packages = [ recap ];
      xdg.configFile = {
        "standup-recap/config".source = ../../home/config/standup-recap/config;
        "standup-recap/prompt.md".source = ../../home/config/standup-recap/prompt.md;
      };

      # Fills today's note from the previous working day. Startup and 09:00 both
      # trigger it; a completed marker makes the second trigger a no-op.
      systemd.user.services.standup-recap = {
        Unit.Description = "Fill today's daily note with the previous working day's activity";
        Service = {
          Type = "oneshot";
          ExecStart = "${recap}/bin/standup-recap";
          TimeoutStartSec = 1200;
        };
      };
      systemd.user.timers.standup-recap = {
        Unit.Description = "Fill the daily note at login and at 09:00 on weekdays";
        Timer = {
          OnStartupSec = "3m";
          OnCalendar = "Mon..Fri 09:00";
          Persistent = true;
        };
        Install.WantedBy = [ "timers.target" ];
      };

      # The launcher reads cached events; refresh runs separately on this timer.
      # A missing feed file leaves the timer inert.
      systemd.user.services.daily-agenda-refresh = {
        Unit = {
          Description = "Refresh the private read-only daily calendar cache";
          ConditionPathExists = credentials;
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${agenda}/bin/daily-agenda --refresh";
          UMask = "0077";
          StandardOutput = "null";
          StandardError = "null";
          TimeoutStartSec = 120;
        };
      };
      systemd.user.timers.daily-agenda-refresh = {
        Unit.Description = "Refresh calendar events every fifteen minutes";
        Timer = {
          OnStartupSec = "2m";
          OnUnitActiveSec = "15m";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    })
  ];
}
