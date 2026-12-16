{
  config,
  lib,
  pkgs,
  hyprTheme,
  hyprMenuPrograms,
  ...
}:
let
  settings = import ../../../home/config/hyprland/settings.nix;
  inherit (config.desktop) allAudioDevices;
  inherit (hyprMenuPrograms) record;
  agentStatus = pkgs.local.agent-usage;
  arxivStatus = pkgs.local.arxiv-status;
  # MPRIS leaves an empty widget when a player starts in Stopped state.
  mediaStatus = pkgs.writeShellApplication {
    name = "hypr-media-status";
    runtimeInputs = [
      pkgs.playerctl
      pkgs.coreutils
    ];
    text = ''
      case $(timeout 2 playerctl status 2>/dev/null || true) in
        Playing) printf '%s\n' '{"text":"","tooltip":"Pause playback"}' ;;
        Paused) printf '%s\n' '{"text":"","tooltip":"Resume playback"}' ;;
        *) printf '%s\n' '{"text":""}' ;;
      esac
    '';
  };
  tailscaleStatus = pkgs.writeShellApplication {
    name = "hypr-tailscale-status";
    runtimeInputs = [
      pkgs.local.tailscale
      pkgs.jq
      pkgs.coreutils
    ];
    text = ''
      raw=$(timeout 5 tailscale status --json 2>/dev/null || true)
      state=$(printf '%s' "$raw" | jq -r '.BackendState // "Unavailable"' 2>/dev/null || printf '%s' Unavailable)
      case "$state" in
        Running)
          class=connected
          label=Connected
          ;;
        NeedsLogin)
          class=warning
          label="Needs login"
          ;;
        *)
          class=disconnected
          label=$state
          ;;
      esac
      jq -nc --arg text "󰖂" --arg class "$class" --arg tooltip "Tailscale: $label" \
        '{text:$text, class:$class, tooltip:$tooltip}'
    '';
  };
  pilotStatus = pkgs.writeShellApplication {
    name = "hypr-pilot-status";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.procps
    ];
    text = ''
      file="''${XDG_RUNTIME_DIR:-}/pilot/waybar.json"
      if [ -r "$file" ] && pgrep -u "$(id -u)" -x pilot-notifier >/dev/null 2>&1; then
        cat "$file"
      else
        printf '%s\n' '{"text":"󰅛","tooltip":"Pilot · offline (notifier not running)","class":"offline"}'
      fi
    '';
  };
  pilotHubUrl =
    let
      url = (config.services.pilot or { }).hubUrl or null;
    in
    if url != null && url != "" then url else "http://terminus:7420";
  pilotHost = builtins.head (
    lib.splitString ":" (
      builtins.head (
        lib.splitString "/" (lib.removePrefix "http://" (lib.removePrefix "https://" pilotHubUrl))
      )
    )
  );
  waybarStyle = ''
    @import url("file://${hyprTheme.file "waybar.css"}");

    window#waybar {
      padding: 4px 0;
      background: alpha(@background, ${toString settings.bar.opacity});
    }

    tooltip {
      background: @background;
      color: @text;
    }

    /* Right-click menus on tray widgets are GTK menus in this process. */
    menu,
    menuitem {
      background-color: @background;
      color: @text;
      border-color: @border;
    }

    menu menuitem:hover,
    menuitem:hover {
      background-color: @selection;
      color: @text;
    }

    #workspaces button {
      padding: 4px 0;
      color: @muted;
    }

    #workspaces button.active {
      color: @accent;
      background: @selection;
    }

    .module {
      padding: 5px 0;
    }

    #battery.critical:not(.charging), #pulseaudio.muted, #custom-recording,
    #custom-notifications.quiet, #custom-agents.alarm, #custom-herdr.blocked,
    #custom-pilot.urgent {
      color: @red;
    }

    #custom-arxiv.unseen, #custom-notifications.unread, #custom-nightlight.active,
    #custom-herdr.done {
      color: @accent;
    }

    #custom-pilot.action {
      color: @yellow;
    }

    #custom-pilot.idle, #custom-pilot.offline {
      color: @muted;
    }

    #custom-herdr.working {
      color: @text;
    }

    /* Optical centring for the asymmetric Wi-Fi glyph. */
    #network.wifi {
      padding-right: 4px;
    }

    #idle_inhibitor.activated {
      color: @accent;
    }

    #custom-controls {
      font-size: 0;
      min-height: 22px;
      min-width: 22px;
      background-image: -gtk-recolor(url("${../../../home/config/hyprland/controls/chevron-up-symbolic.svg}"));
      background-size: 16px 16px;
      background-position: center;
      background-repeat: no-repeat;
    }

    /* Waybar marks a click-open drawer PRELIGHT until it is collapsed. */
    #controls:hover #custom-controls {
      background-image: -gtk-recolor(url("${../../../home/config/hyprland/controls/chevron-down-symbolic.svg}"));
    }
  '';
in
{
  home.packages = [ pkgs.playerctl ];

  programs.waybar = {
    enable = true;
    systemd.enable = false;
    settings = [
      (lib.recursiveUpdate {
        layer = "top";
        position = settings.bar.position;
        width = settings.bar.width;
        exclusive = true;
        modules-left = settings.bar.modulesLeft;
        modules-center = settings.bar.modulesCenter;
        modules-right =
          settings.bar.modulesRight ++ lib.optional config.desktop.localAi.enable "custom/local-ai";
        "custom/local-ai" = {
          format = "󰧑";
          tooltip-format = "Local AI";
          on-click = "hypr-local-ai";
        };
        "hyprland/workspaces" = {
          format = "{id}";
          on-click = "activate";
          all-outputs = true;
        };
        "custom/launcher" = {
          format = "󱄅";
          tooltip-format = "Applications · right-click Files";
          on-click = settings.bar.commands.launcher;
          on-click-right = settings.bar.commands.files;
        };
        "custom/pilot" = {
          exec = "${pilotStatus}/bin/hypr-pilot-status";
          return-type = "json";
          format = "{}";
          interval = 15;
          signal = 12;
          tooltip = true;
          on-click = "hypr-open 'brave-${pilotHost}*' brave --app=${pilotHubUrl}/inbox";
          on-click-right = "pilot-menu";
        };
        "custom/agents" = {
          exec = "${agentStatus}/bin/hypr-agent-status";
          return-type = "json";
          format = "{}";
          interval = 30;
          signal = 9;
          tooltip = true;
          on-click = settings.bar.commands.agents;
          on-click-right = "${settings.bar.commands.agents} refresh";
          on-click-middle = "${settings.bar.commands.agents} next";
        };
        "custom/herdr" = {
          exec = "hypr-herdr-status";
          return-type = "json";
          format = "{}";
          interval = 5;
          hide-empty-text = true;
          tooltip = true;
          on-click = settings.bar.commands.herdr;
        };
        "custom/monitor" = {
          format = "󰍹";
          tooltip-format = "Display & brightness";
          on-click = settings.bar.commands.monitor;
        };
        "custom/nightlight" = {
          exec = "hypr-nightlight waybar";
          return-type = "json";
          format = "{}";
          interval = 15;
          signal = 11;
          tooltip = true;
          on-click = "${settings.bar.commands.nightlight} && pkill -RTMIN+11 waybar";
        };
        "custom/stats" = {
          format = "󰍛";
          tooltip-format = "System monitor (OmaStats)";
          on-click = settings.bar.commands.stats;
        };
        "custom/webcam" = {
          format = "󰄀";
          tooltip-format = "Camera background (right-click) · Webcam controls (left-click)";
          on-click = settings.bar.commands.webcam;
          on-click-right = "hypr-controls camera-bg";
        };
        "custom/github" = {
          format = "󰊤";
          tooltip-format = "GitHub dashboard";
          on-click = settings.bar.commands.github;
        };
        "custom/weather" = {
          format = "󰐷";
          tooltip = "Weather radar";
          on-click = settings.bar.commands.weather;
        };
        "custom/arxiv" = {
          exec = "${arxivStatus}/bin/hypr-arxiv-status";
          return-type = "json";
          format = "{}";
          interval = 30;
          signal = 10;
          tooltip = true;
          on-click = settings.bar.commands.arxiv;
          on-click-right = "${settings.bar.commands.arxiv} refresh";
        };
        "custom/recording" = {
          exec = "printf '%s' '●'";
          exec-if = "${record}/bin/hypr-record status";
          signal = 8;
          interval = "once";
          tooltip = "Recording · Super+V to stop";
          on-click = "${record}/bin/hypr-record";
        };
        clock = {
          format = "{:%H\n%M}";
          tooltip-format = "{:%A %d %B %Y} · right-click World Clock";
          on-click = settings.bar.commands.calendar;
          on-click-right = settings.bar.commands.elsewhen;
        };
        tray.spacing = settings.bar.traySpacing;
        pulseaudio = {
          format = "{icon}";
          format-muted = "󰝟";
          format-icons.default = [
            ""
            ""
            ""
          ];
          tooltip-format =
            if allAudioDevices then
              "All outputs · selected: {desc}, {volume}%"
            else
              "Output: {volume}% · {desc}";
          on-click = settings.bar.commands.audio;
          on-click-right =
            if allAudioDevices then
              "hypr-audio-controls output mute toggle"
            else
              "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
          on-scroll-up =
            if allAudioDevices then
              "hypr-audio-controls output volume 5%+"
            else
              "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+";
          on-scroll-down =
            if allAudioDevices then
              "hypr-audio-controls output volume 5%-"
            else
              "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
        };
        "pulseaudio#microphone" = {
          format = "{format_source}";
          format-source = "";
          format-source-muted = "";
          tooltip-format =
            if allAudioDevices then
              "All microphones · selected: {volume_source}%"
            else
              "Microphone: {volume_source}%";
          on-click = settings.bar.commands.audio;
          on-click-right =
            if allAudioDevices then
              "hypr-audio-controls input mute toggle"
            else
              "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
          on-scroll-up =
            if allAudioDevices then
              "hypr-audio-controls input volume 5%+"
            else
              "wpctl set-volume -l 1 @DEFAULT_AUDIO_SOURCE@ 5%+";
          on-scroll-down =
            if allAudioDevices then
              "hypr-audio-controls input volume 5%-"
            else
              "wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%-";
        };
        "custom/media" = {
          exec = "${mediaStatus}/bin/hypr-media-status";
          return-type = "json";
          format = "{}";
          interval = 3;
          hide-empty-text = true;
          on-click = "playerctl play-pause";
          on-click-middle = "playerctl next";
          on-click-right = settings.bar.commands.music;
        };
        network = {
          format-wifi = "";
          format-ethernet = "󰈀";
          format-disconnected = "󰤭";
          tooltip-format-wifi = "{essid} · {signalStrength}%\n{ipaddr}/{cidr}";
          tooltip-format-ethernet = "{ifname}\n{ipaddr}/{cidr}";
          tooltip-format-disconnected = "Disconnected · click to connect";
          on-click = settings.bar.commands.network;
        };
        bluetooth = {
          format = "";
          format-connected = "󰂱";
          format-disabled = "󰂲";
          tooltip-format = "Bluetooth: {status}";
          tooltip-format-connected = "{device_enumerate}";
          tooltip-format-enumerate-connected = "{device_alias}";
          on-click = settings.bar.commands.bluetooth;
        };
        "custom/tailscale" = {
          exec = "${tailscaleStatus}/bin/hypr-tailscale-status";
          return-type = "json";
          format = "{}";
          interval = 15;
          tooltip = true;
          on-click = settings.bar.commands.tailscale;
          on-click-right = "${settings.bar.commands.tailscale} toggle";
        };
        idle_inhibitor = {
          format = "{icon}";
          format-icons = {
            activated = "󰅶";
            deactivated = "󰾪";
          };
          tooltip-format-activated = "Stay awake enabled · click to restore idle locking";
          tooltip-format-deactivated = "Click to stay awake";
        };
        battery = {
          format = "{icon}";
          format-charging = "󰂄";
          format-full = "";
          format-icons = [
            ""
            ""
            ""
            ""
            ""
          ];
          states = {
            warning = 25;
            critical = 10;
          };
          tooltip-format = "{capacity}% · {timeTo}";
          on-click = settings.bar.commands.battery;
        };
        "custom/notifications" = {
          exec = "hypr-notification-status";
          return-type = "json";
          format = "{}";
          interval = 5;
          tooltip = true;
          on-click = settings.bar.commands.notifications;
          on-click-right = "${settings.bar.commands.notifications} dnd";
        };
        "custom/session" = {
          format = settings.bar.sessionLabel;
          on-click = settings.bar.commands.power;
          tooltip-format = "Lock, suspend, hibernate, log out and power";
        };
      } settings.bar.widgets)
    ];
    style = waybarStyle;
  };
  systemd.user.services.waybar = {
    Unit = {
      Description = "Waybar for the Hyprland session";
      PartOf = [ "hyprland-session.target" ];
      After = [ "hyprland-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStartPre = "${hyprTheme.seed}/bin/hypr-theme-seed";
      ExecStart = "${pkgs.waybar}/bin/waybar";
      ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR2 $MAINPID";
      Restart = "on-failure";
      RestartSec = 2;
      MemoryLow = "128M";
      ManagedOOMPreference = "avoid";
    };
    Install.WantedBy = [ "hyprland-session.target" ];
  };
}
