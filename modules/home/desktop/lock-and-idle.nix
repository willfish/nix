{
  config,
  lib,
  pkgs,
  hyprTheme,
  ...
}:
let
  settings = import ../../../home/config/hyprland/settings.nix;
  ttfx = pkgs.local.ttfx;
  screensaver = pkgs.writeShellApplication {
    name = "hypr-screensaver";
    runtimeInputs = [
      ttfx
      pkgs.hyprland
      pkgs.jq
      pkgs.procps
    ];
    text = lib.removePrefix "#!/usr/bin/env bash\n" (
      builtins.readFile ../../../home/config/hyprland/screensaver.sh
    );
  };
  ghosttyScreensaverConfig = pkgs.writeText "ghostty-screensaver" ''
    window-padding-x = 0
    window-padding-y = 0
    window-padding-color = extend-always
    gtk-single-instance = false
    class = org.omarchy.screensaver
    font-size = 18
  '';
  launchScreensaver = pkgs.writeShellApplication {
    name = "hypr-launch-screensaver";
    runtimeInputs = [
      pkgs.ghostty
      pkgs.hyprland
      pkgs.jq
      pkgs.socat
      screensaver
    ];
    text = ''
      export GHOSTTY_SCREENSAVER_CONFIG=${lib.escapeShellArg ghosttyScreensaverConfig}
      ${lib.removePrefix "#!/usr/bin/env bash\n" (
        builtins.readFile ../../../home/config/hyprland/launch-screensaver.sh
      )}
    '';
  };
  stopScreensaver = pkgs.writeShellScript "hypr-stop-screensaver" ''
    ${pkgs.hyprland}/bin/hyprctl eval 'hl.config({ cursor = { invisible = false } })' >/dev/null 2>&1 \
      || ${pkgs.hyprland}/bin/hyprctl keyword cursor:invisible false >/dev/null 2>&1 \
      || true
    ${pkgs.procps}/bin/pkill -x ttfx >/dev/null 2>&1 || true
    ${pkgs.procps}/bin/pkill -f '[o]rg.omarchy.screensaver' >/dev/null 2>&1 || true
  '';
  agentAwake = pkgs.local.herdr-sleep-inhibit;
  # Avoid NVIDIA EGL allocation failures and Hyprlock's output-recreation
  # failure on this shared display/compute GPU. Swaylock renders with Cairo.
  lockerName = config.desktop.locker;
  useSwaylock = lockerName == "swaylock";
  lockerPackage = if useSwaylock then pkgs.swaylock else pkgs.hyprlock;
  lockScreen = pkgs.writeShellApplication {
    name = "hypr-lock";
    text = ''
      ${stopScreensaver}
      if ${pkgs.procps}/bin/pidof ${lockerName} >/dev/null; then
        exit 0
      fi
      exec ${lockerPackage}/bin/${lockerName} "$@"
    '';
  };
in
assert lib.assertMsg (
  settings.idle.screensaverSeconds < settings.idle.lockSeconds
  && settings.idle.lockSeconds < settings.idle.displayOffSeconds
) "idle timeouts must run screensaver, then lock, then display off";
{
  options.desktop.locker = lib.mkOption {
    type = lib.types.enum [
      "hyprlock"
      "swaylock"
    ];
    default = "hyprlock";
    description = "Screen locker for the Hyprland session.";
  };

  config = {
    _module.args.hyprLockScreen = lockScreen;

    home.packages = [
      lockScreen
      screensaver
      launchScreensaver
    ];

    programs.swaylock = lib.mkIf useSwaylock {
      enable = true;
    };
    # Swaylock has no include directive; read the active theme on each lock.
    xdg.configFile."swaylock/config" = lib.mkIf config.programs.swaylock.enable {
      source = config.lib.file.mkOutOfStoreSymlink (hyprTheme.file "swaylock.conf");
    };

    # Theme hyprlock.conf is sourced for $theme_* only. Do not also let that
    # file declare background or input-field: Hyprlock adds a widget per block.
    programs.hyprlock = {
      enable = !useSwaylock;
      settings = {
        source = hyprTheme.file "hyprlock.conf";
        general = {
          hide_cursor = true;
          ignore_empty_input = true;
        };
        background = {
          monitor = "";
          # Empty path is a solid fill. path=screenshot is a capture, not a theme.
          path = "";
          color = "$theme_background";
        };
        input-field = {
          monitor = "";
          size = "280, 48";
          position = "0, -40";
          halign = "center";
          valign = "center";
          font_family = "$theme_mono_font";
          font_color = "$theme_text";
          inner_color = "$theme_surface";
          outer_color = "$theme_accent";
          fail_color = "$theme_fail";
          check_color = "$theme_check";
          placeholder_text = "Password";
          rounding = "$theme_rounding";
          outline_thickness = "$theme_border_size";
          fade_on_empty = false;
          dots_center = true;
        };
        label = [
          {
            monitor = "";
            text = "$TIME";
            font_family = "$theme_mono_font";
            font_size = "$theme_font_size";
            color = "$theme_text";
            position = "0, 80";
            halign = "center";
            valign = "center";
          }
        ];
      };
    };

    services.hypridle = {
      enable = true;
      systemdTarget = "hyprland-session.target";
      settings = {
        general = {
          # inhibit_sleep=2 waits for the Wayland lock notification when
          # lock_cmd starts the locker and before_sleep_cmd locks the session.
          # A foreground locker in before_sleep either blocks suspend or
          # returns before the lock is up.
          inhibit_sleep = 2;
          lock_cmd = "${lockScreen}/bin/hypr-lock";
          before_sleep_cmd = "${pkgs.systemd}/bin/loginctl lock-session";
          after_sleep_cmd = "${pkgs.hyprland}/bin/hyprctl dispatch dpms on";
        };
        listener = [
          {
            # No on-resume. Mapping the screensaver resets ext-idle-notify
            # with no seat input, and that resume is the only one hypridle
            # emits until the next idle. The screensaver exits on input.
            timeout = settings.idle.screensaverSeconds;
            on-timeout = "${launchScreensaver}/bin/hypr-launch-screensaver";
          }
          {
            timeout = settings.idle.lockSeconds;
            on-timeout = "${stopScreensaver}; ${pkgs.systemd}/bin/loginctl lock-session";
          }
          {
            timeout = settings.idle.displayOffSeconds;
            on-timeout = "${pkgs.hyprland}/bin/hyprctl dispatch dpms off";
            on-resume = "${pkgs.hyprland}/bin/hyprctl dispatch dpms on";
          }
        ];
      };
    };

    xdg.configFile."omarchy/branding/screensaver.txt".source =
      ../../../home/config/hyprland/screensaver.txt;
    # Herdr reports working, blocked, idle and done. Hold logind idle and
    # sleep only while an agent is working. A missing socket fails open.
    systemd.user.services.herdr-agent-awake = {
      Unit = {
        Description = "Hold idle and sleep while a Herdr agent is working";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
      };
      Service = {
        ExecStart = "${agentAwake}/bin/herdr-agent-awake";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
