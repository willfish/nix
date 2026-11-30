{
  config,
  lib,
  pkgs,
  hyprTheme,
  ...
}:
let
  settings = import ../../../home/config/hyprland/settings.nix;
  wallpaper = pkgs.writeShellScript "hypr-wallpaper" ''
    image=${lib.escapeShellArg (hyprTheme.file "wallpaper.png")}
    live="''${image%/*}/wallpaper-live.png"
    # theme-menu materialises wallpaper.png. The cycle timer may replace
    # the shown file with the next image from that theme's backgrounds.
    # Do not fall back to a store image: that would keep every selected
    # wallpaper in the Home Manager closure.
    if [ -s "$live" ]; then
      image=$live
    fi
    if [ ! -s "$image" ]; then
      exit 0
    fi
    exec ${pkgs.swaybg}/bin/swaybg --image "$image" --mode ${lib.escapeShellArg settings.wallpaper.mode}
  '';
  wallpaperCycleHelper = pkgs.local.wallpaper-cycle;
  wallpaperCycle = pkgs.writeShellApplication {
    name = "hypr-wallpaper-cycle";
    runtimeInputs = [
      pkgs.imagemagick
      pkgs.systemd
      pkgs.nix
    ];
    text = ''
      state="''${XDG_STATE_HOME:-$HOME/.local/state}/theme-menu"
      direction=next
      case "''${1:-}" in
        "" | next) ;;
        previous) direction=previous ;;
        *)
          echo 'Usage: hypr-wallpaper-cycle [next|previous]' >&2
          exit 2
          ;;
      esac
      status=0
      ${wallpaperCycleHelper}/bin/wallpaper-cycle \
        --state "$state" \
        --catalogue ${lib.escapeShellArg "${config.xdg.configHome}/theme-menu/catalogue.json"} \
        --flake ${lib.escapeShellArg config.dotfiles.sourceDirectory} \
        --direction "$direction" \
        || status=$?
      if [ "$status" -eq 0 ]; then
        systemctl --user restart hypr-wallpaper.service
      elif [ "$status" -ne 3 ]; then
        exit "$status"
      fi
    '';
  };
in
{
  home.packages = [ wallpaperCycle ];

  systemd.user.services.hypr-wallpaper = {
    Unit = {
      Description = "Theme wallpaper for the Hyprland session";
      PartOf = [ "hyprland-session.target" ];
      After = [ "hyprland-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      # Theme changes restart this on purpose. The default start limit
      # treats that as a crash loop and then leaves the desktop blank.
      StartLimitIntervalSec = 0;
    };
    Service = {
      ExecStart = toString wallpaper;
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };
  systemd.user.services.hypr-wallpaper-cycle = lib.mkIf (settings.wallpaper.intervalMinutes > 0) {
    Unit.Description = "Advance to the next wallpaper in the picked theme";
    Service = {
      Type = "oneshot";
      ExecStart = "${wallpaperCycle}/bin/hypr-wallpaper-cycle";
    };
  };
  systemd.user.timers.hypr-wallpaper-cycle = lib.mkIf (settings.wallpaper.intervalMinutes > 0) {
    Unit.Description = "Rotate the picked theme's wallpapers";
    Timer = {
      # OnStartupSec is relative to the user manager, which is already
      # running, so enabling the timer would rotate immediately.
      OnActiveSec = "${toString settings.wallpaper.intervalMinutes}min";
      OnUnitActiveSec = "${toString settings.wallpaper.intervalMinutes}min";
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };
}
