{
  config,
  lib,
  pkgs,
  hostName,
  hostTheme,
  isGraphicalLinux,
  upstreamSources,
  ...
}:
{
  imports = [
    ./hyprland-panels.nix
    ./launcher.nix
    ./omarchy-spotify.nix
    ./omapager.nix
    ./omarchy-local-ai.nix
  ];

  config = lib.mkIf isGraphicalLinux (
    let
      settings = import ../config/hyprland/settings.nix;
      isFoundation = hostName == "foundation";
      dockDisplays = pkgs.writeShellApplication {
        name = "hypr-dock-displays";
        runtimeInputs = [
          pkgs.hyprland
          pkgs.jq
          pkgs.socat
        ];
        text = ''
          apply_layout() {
            local state docked panel_disabled result
            state=$(hyprctl -j monitors all | jq -r '
              any(.[]; (.name | test("^(DP|HDMI-A|DVI-[DI]|VGA)-")) and (.disabled | not)) as $docked
              | .[] | select(.name == "eDP-1")
              | [$docked, .disabled] | @tsv
            ')
            [[ -n "$state" ]] || return 0
            read -r docked panel_disabled <<< "$state"
            [[ "$docked" != "$panel_disabled" ]] || return 0

            if [[ "$docked" == true ]]; then
              result=$(hyprctl keyword monitor 'eDP-1,disable')
            else
              # Restore the configured panel immediately, even with no external
              # output left to render a frame and apply a deferred monitor rule.
              result=$(hyprctl reload)
            fi
            if [[ "$result" != ok ]]; then
              printf 'hypr-dock-displays: %s\n' "$result" >&2
              return 1
            fi
          }

          socat -u "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock" - | {
            apply_layout
            while IFS= read -r event; do
              case "$event" in
                monitoradded\>\>*|monitorremoved\>\>*|configreloaded\>\>*) apply_layout ;;
              esac
            done
          }
        '';
      };
      allAudioDevices = hostName == "andromeda";
      audioControls = import ../../programs/audio-controls { inherit pkgs; };
      omarchy = import ./themes/omarchy.nix { inherit lib pkgs; };
      ttfx = pkgs.callPackage ./ttfx.nix {
        source = upstreamSources.ttfx;
      };
      agentStatus = import ../../programs/agent-usage { inherit pkgs; };
      arxivStatus = import ../../programs/arxiv-status { inherit pkgs; };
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
          pkgs.tailscale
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
      screensaver = pkgs.writeShellApplication {
        name = "hypr-screensaver";
        runtimeInputs = [
          ttfx
          pkgs.hyprland
          pkgs.jq
          pkgs.procps
        ];
        text = lib.removePrefix "#!/usr/bin/env bash\n" (
          builtins.readFile ../config/hyprland/screensaver.sh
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
            builtins.readFile ../config/hyprland/launch-screensaver.sh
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
      catalogue = import ./themes/palettes.nix;
      themeRender = import ./themes/hyprland.nix { inherit lib; };
      voiceFeatures = import ./voice-supported.nix { inherit pkgs hostName; };
      themeState = "${config.xdg.stateHome}/theme-menu/active";
      themeFile = name: "${themeState}/${name}";
      paletteFor =
        name:
        if name == null then
          hostTheme
        else
          catalogue.${name} or (
            let
              matches = lib.filterAttrs (
                _: theme:
                theme.herdr.name == name || theme.herdr.dark_name == name || theme.herdr.light_name == name
              ) catalogue;
            in
            if matches == { } then
              throw "hyprland appearance.palette is unknown: ${name}"
            else
              builtins.head (lib.attrValues matches)
          );
      selectedPalette = paletteFor settings.appearance.palette;
      wallpaper = pkgs.writeShellScript "hypr-wallpaper" ''
        image=${lib.escapeShellArg (themeFile "wallpaper.png")}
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
      wallpaperCycleHelper = import ../../programs/wallpaper-cycle { inherit pkgs; };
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
      base16Tokens = [
        "base00"
        "base01"
        "base02"
        "base03"
        "base04"
        "base05"
        "base06"
        "base07"
        "base08"
        "base09"
        "base0A"
        "base0B"
        "base0C"
        "base0D"
        "base0E"
        "base0F"
      ];
      paletteOverrides =
        mode:
        let
          raw = settings.appearance.paletteOverrides.${mode} or { };
        in
        lib.mapAttrs (
          name: value:
          let
            colour = toString value;
          in
          if !(builtins.elem name base16Tokens) then
            throw "appearance.paletteOverrides.${mode}.${name} is not a Base16 token"
          else if builtins.match "[0-9A-Fa-f]{6}" colour == null then
            throw "appearance.paletteOverrides.${mode}.${name} must be six hex digits"
          else
            colour
        ) raw;
      renderMode =
        mode:
        themeRender.render {
          inherit mode;
          inherit (settings) appearance;
          palette = selectedPalette.${mode} // paletteOverrides mode;
        };
      modeAssets =
        mode:
        pkgs.linkFarm "hyprland-theme-${mode}" (
          lib.mapAttrsToList (name: text: {
            inherit name;
            path = pkgs.writeText "hyprland-${mode}-${builtins.replaceStrings [ "/" ] [ "-" ] name}" text;
          }) (renderMode mode)
        );
      themeFallback = pkgs.linkFarm "hyprland-theme-fallback" [
        {
          name = "dark";
          path = modeAssets "dark";
        }
        {
          name = "light";
          path = modeAssets "light";
        }
      ];
      themeSeed = pkgs.writeShellApplication {
        name = "hypr-theme-seed";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          state="''${XDG_STATE_HOME:-$HOME/.local/state}/theme-menu/active"
          mkdir -p "$state"
          mode=${selectedPalette.nativeMode}
          if [ -f "$state/../mode" ]; then
            mode="$(< "$state/../mode")"
          fi
          if [ -n "''${HYPR_THEME_MODE:-}" ]; then
            mode="$HYPR_THEME_MODE"
          fi
          case "$mode" in
            light | dark) ;;
            *)
              printf 'hypr-theme-seed: unknown mode %s\n' "$mode" >&2
              exit 1
              ;;
          esac
          for name in hyprland.conf fuzzel.ini walker.css waybar.css hyprlock.conf swaylock.conf gtk.css mako.conf colors.toml shell.toml; do
            if [ ! -s "$state/$name" ]; then
              install -m 0644 ${themeFallback}/"$mode/$name" "$state/$name"
            fi
          done
        '';
      };
      fuzzelConfig = pkgs.writeText "hyprland-fuzzel.ini" ''
        include=${themeFile "fuzzel.ini"}
        width=${toString settings.launcher.width}
        lines=${toString settings.launcher.lines}
        anchor=${settings.launcher.anchor}
        layer=${settings.launcher.layer}
        terminal=${settings.launcher.terminal}
        match-mode=${settings.launcher.matchMode}
        minimal-lines=yes
      '';
      launcher = pkgs.writeShellApplication {
        name = "hypr-launcher-fallback";
        runtimeInputs = [
          pkgs.fuzzel
          themeSeed
        ];
        text = ''
          hypr-theme-seed
          exec fuzzel --config ${fuzzelConfig}
        '';
      };
      presentations = pkgs.writeShellApplication {
        name = "hypr-presentations";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.findutils
          pkgs.fuzzel
          pkgs.ghostty
          pkgs.libnotify
          themeSeed
        ];
        text = ''
          root="$HOME/Presentations"
          mkdir -p "$root"
          mapfile -d "" -t decks < <(
            find "$root" -type f -iname '*.md' -printf '%T@ %P\0' \
              | sort -znr | cut -z -d ' ' -f 2-
          )
          if [ "''${#decks[@]}" -eq 0 ]; then
            notify-send "Presentations" "Add Markdown slides to ~/Presentations to get started."
            exit 0
          fi

          hypr-theme-seed
          if ! index=$(printf '%s\0' "''${decks[@]}" | fuzzel \
            --config ${fuzzelConfig} --dmenu0 --index \
            --match-mode=fzf --no-sort --width=70 --prompt "Presentations > "); then
            exit 0
          fi
          [[ "$index" =~ ^[0-9]+$ ]] || exit 0
          (( index < ''${#decks[@]} )) || exit 0

          exec ghostty --class=com.william.presentation \
            --gtk-single-instance=false --title="Presentation" \
            --window-width=110 --window-height=38 --background-opacity=1 \
            -e ${config.programs.neovim.finalPackage}/bin/nvim \
            -c Presenting -- "$root/''${decks[index]}"
        '';
      };
      # Focus an existing window whose class is one of the :-separated names,
      # otherwise launch the command. A name ending in * matches that prefix,
      # for Brave app windows whose class grows a profile suffix. The separator
      # is a colon because Hyprland runs bind commands through a shell, where a
      # pipe would split the command.
      openApp = pkgs.writeShellApplication {
        name = "hypr-open";
        runtimeInputs = [
          pkgs.hyprland
          pkgs.jq
        ];
        text = ''
          class_alts="$1"
          shift
          if [ -z "$class_alts" ] || [ "$#" -eq 0 ]; then
            echo "usage: hypr-open CLASS[:CLASS...] COMMAND..." >&2
            exit 2
          fi
          address="$(hyprctl clients -j | jq -r --arg alts "$class_alts" '
            ($alts | split(":")) as $want
            | first(.[] | select(
                (.class as $c | $want | any(
                    . as $alt
                    | if ($alt | endswith("*")) then
                        $c | startswith($alt[0:-1])
                      else
                        $alt == $c
                      end
                  ))
                or (
                  ($want | index("com.william.cliamp"))
                  and (
                    .title == "cliamp"
                    or (.title | endswith(" | cliamp"))
                  )
                )
              ) | .address) // empty
          ')"
          if [ -n "$address" ]; then
            hyprctl dispatch focuswindow "address:$address"
          else
            exec "$@"
          fi
        '';
      };
      sessionField =
        value:
        if lib.hasInfix "\t" value || lib.hasInfix "\n" value then
          throw "hyprland session menu fields cannot contain tabs or newlines"
        else
          value;
      sessionActions = [
        "lock"
        "display-off"
        "display-toggle"
        "suspend"
        "hibernate"
        "logout"
        "reboot"
        "poweroff"
      ];
      sessionLabels = map (entry: entry.label) settings.session.entries;
      sessionMenuFile = pkgs.writeText "hypr-session-menu.tsv" (
        lib.concatMapStrings (
          entry:
          if !(builtins.elem entry.action sessionActions) then
            throw "hyprland session action is unknown: ${entry.action}"
          else if lib.count (label: label == entry.label) sessionLabels > 1 then
            throw "hyprland session menu label is duplicated: ${entry.label}"
          else
            lib.concatStringsSep "\t" [
              (sessionField entry.label)
              entry.action
              (if entry.confirm then "1" else "0")
              (sessionField entry.confirmText)
            ]
            + "\n"
        ) settings.session.entries
      );
      record = pkgs.writeShellApplication {
        name = "hypr-record";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.ffmpeg
          pkgs.gpu-screen-recorder
          pkgs.hyprland
          pkgs.jq
          pkgs.libnotify
          pkgs.mpv
          pkgs.nautilus
          pkgs.procps
          pkgs.slurp
          pkgs.wl-clipboard
        ];
        text = builtins.readFile ../config/hyprland/record.sh;
      };
      agentAwake = import ../../programs/herdr-sleep-inhibit { inherit pkgs; };
      # Avoid NVIDIA EGL allocation failures and Hyprlock's output-recreation
      # failure on this shared display/compute GPU. Swaylock renders with Cairo.
      useSwaylock = hostName == "andromeda";
      lockerName = if useSwaylock then "swaylock" else "hyprlock";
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
      session = pkgs.writeShellApplication {
        name = "hypr-session";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.fuzzel
          pkgs.gawk
          lockScreen
          pkgs.libnotify
          pkgs.systemd
        ];
        text = ''
          export HYPR_SESSION_FUZZEL_CONFIG=${lib.escapeShellArg fuzzelConfig}
          export HYPR_SESSION_PROMPT=${lib.escapeShellArg settings.session.prompt}
          export HYPR_SESSION_CONFIRM_NO=${lib.escapeShellArg settings.session.confirmNo}
          export HYPR_SESSION_CONFIRM_YES=${lib.escapeShellArg settings.session.confirmYes}
          export HYPR_SESSION_MENU_FILE=${sessionMenuFile}
          export HYPR_SESSION_STOP_LOCAL_LLM=${if hostName == "andromeda" then "1" else "0"}
          ${builtins.readFile ../config/hyprland/session.sh}
        '';
      };
      screenshotDirectory =
        if settings.screenshot.directory == null then
          "${config.home.homeDirectory}/Pictures/Screenshots"
        else
          settings.screenshot.directory;
      sattyConfig = (pkgs.formats.toml { }).generate "satty-config.toml" (
        lib.recursiveUpdate {
          general.output-filename = "${screenshotDirectory}/screenshot-%Y%m%d-%H%M%S.png";
        } settings.screenshot.satty
      );
      workspaceBinds = lib.concatMap (n: [
        "${settings.bindings.workspaceMod}, ${toString n}, Switch to workspace ${toString n}, workspace, ${toString n}"
        "${settings.bindings.workspaceMoveMod}, ${toString n}, Move window to workspace ${toString n}, movetoworkspace, ${toString n}"
      ]) (lib.genList (i: i + 1) settings.workspaces);
      voiceBinds =
        lib.optionals voiceFeatures.stt [
          settings.voice.interact
          settings.voice.send
          settings.voice.menu
        ]
        ++ lib.optionals voiceFeatures.pi [ settings.voice.read ];
      colourFields = {
        "col.active_border" = "$theme_active_border";
        "col.inactive_border" = "$theme_inactive_border";
      };
      shadowColours = lib.filterAttrs (_: value: value != null) {
        color = settings.appearance.colors.shadow;
        color_inactive = settings.appearance.colors.shadowInactive;
      };
      waybarStyle = ''
        @import url("file://${themeFile "waybar.css"}");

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
        #custom-notifications.quiet, #custom-agents.alarm {
          color: @red;
        }

        #custom-arxiv.unseen {
          color: @accent;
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
          background-image: -gtk-recolor(url("${../config/hyprland/controls/chevron-up-symbolic.svg}"));
          background-size: 16px 16px;
          background-position: center;
          background-repeat: no-repeat;
        }

        /* Waybar marks a click-open drawer PRELIGHT until it is collapsed. */
        #controls:hover #custom-controls {
          background-image: -gtk-recolor(url("${../config/hyprland/controls/chevron-down-symbolic.svg}"));
        }
      '';
    in
    assert lib.assertMsg (
      settings.idle.screensaverSeconds < settings.idle.lockSeconds
      && settings.idle.lockSeconds < settings.idle.displayOffSeconds
    ) "idle timeouts must run screensaver, then lock, then display off";
    {
      home.packages = [
        launcher
        openApp
        presentations
        pkgs.grimblast
        record
        session
        lockScreen
        screensaver
        launchScreensaver
        themeSeed
        wallpaperCycle
        pkgs.brightnessctl
        pkgs.playerctl
        pkgs.fuzzel
        pkgs.grim
        pkgs.satty
        pkgs.slurp
        pkgs.wl-clipboard
      ]
      ++ lib.optional allAudioDevices audioControls;

      home.activation.seedHyprlandTheme = lib.hm.dag.entryBefore [ "applySelectedPalette" ] ''
        run ${themeSeed}/bin/hypr-theme-seed
      '';

      # Legacy hyprlang, not hyprland.lua. 0.55 prefers Lua when both exist,
      # and the theme fragment is a sourced hyprlang file.
      wayland.windowManager.hyprland = {
        enable = true;
        # stateVersion 26.05 defaults to a Lua emitter that is not the 0.55 API.
        # Hyprland uses hyprlang when hyprland.lua is absent.
        configType = "hyprlang";
        package = pkgs.hyprland;
        portalPackage = null;
        settings = {
          source = themeFile "hyprland.conf";
          monitor = [
            ",preferred,auto,auto"
          ]
          ++ lib.optionals isFoundation [
            "eDP-1,preferred,auto,2"
            # The ultrawide advertises a 16:9 4K input as preferred on this link.
            "desc:LG Electronics LG ULTRAGEAR+,3440x1440@144,auto,1"
          ];
          exec-once = [ "theme-menu --reapply" ];
          "$mainMod" = settings.bindings.mainMod;
          exec-shutdown = "${pkgs.systemd}/bin/systemctl --user stop hyprland-session.target";
          general = {
            gaps_in = settings.appearance.gapsIn;
            gaps_out = settings.appearance.gapsOut;
            float_gaps = settings.appearance.floatGaps;
            layout = settings.window.layout;
            resize_on_border = settings.window.resizeOnBorder;
          }
          // colourFields;
          decoration = {
            active_opacity = settings.appearance.activeOpacity;
            inactive_opacity = settings.appearance.inactiveOpacity;
            shadow = {
              enabled = settings.appearance.shadow;
              range = settings.appearance.shadowRange;
              render_power = 3;
            }
            // shadowColours;
            blur = {
              enabled = settings.appearance.blur;
              size = 3;
              passes = 1;
            };
          };
          # Omarchy turns workspace slides off. The compiled-in fallback is an
          # 800ms default-bezier slide, which jolts in the middle of a switch.
          animations = {
            enabled = true;
            animation = [ "workspaces, 0" ];
          };
          dwindle.preserve_split = settings.window.preserveSplit;
          env = [
            "XCURSOR_THEME,${settings.cursor.theme}"
            "XCURSOR_SIZE,${toString settings.cursor.size}"
            "HYPRCURSOR_SIZE,${toString settings.cursor.size}"
            # Qt's built-in file dialog is the light Fusion navigator. gtk3
            # uses the themed GTK chooser. Packaged Qt apps already ship the
            # FileChooser schema; do not set this without that schema.
            "QT_QPA_PLATFORMTHEME,gtk3"
          ];
          cursor = {
            hide_on_key_press = settings.cursor.hideOnKeyPress;
            warp_on_change_workspace = settings.cursor.warpOnChangeWorkspace;
          };
          input = {
            kb_layout = settings.window.keyboardLayout;
            follow_mouse = if settings.window.focusFollowsCursor then 1 else 0;
            touchpad.natural_scroll = settings.window.naturalScroll;
          };
          misc = {
            disable_hyprland_logo = true;
            force_default_wallpaper = 0;
            mouse_move_enables_dpms = true;
            key_press_enables_dpms = true;
            font_family = "$theme_mono_font";
          };
          group = {
            "col.border_active" = "$theme_accent";
            "col.border_inactive" = "$theme_border";
            "col.border_locked_active" = "$theme_check";
            "col.border_locked_inactive" = "$theme_muted";
          };
          bindd =
            settings.bindings.bindd
            ++ [
              "SUPER SHIFT, R, Presentations, exec, ${presentations}/bin/hypr-presentations"
              "SUPER, V, Screenrecording, exec, ${record}/bin/hypr-record"
              "SUPER ALT, V, Screenrecording with camera, exec, ${record}/bin/hypr-record face"
              "SUPER CTRL, V, Video message, exec, ${record}/bin/hypr-record camera"
            ]
            ++ workspaceBinds
            ++ voiceBinds;
          inherit (settings.bindings) bindr bindm;
          bindle = map (
            if allAudioDevices then
              lib.replaceStrings
                [
                  "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"
                  "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
                  "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"
                  "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"
                ]
                [
                  "hypr-audio-controls output volume 5%+"
                  "hypr-audio-controls output volume 5%-"
                  "hypr-audio-controls output mute toggle"
                  "hypr-audio-controls input mute toggle"
                ]
            else
              lib.id
          ) settings.bindings.bindle;
          windowrule =
            map (rule: {
              inherit (rule) name float;
              "match:class" = rule.class;
            }) settings.floating.rules
            ++ [
              {
                name = "presentation";
                "match:class" = "^com\\.william\\.presentation$";
                float = true;
                center = true;
              }
              {
                name = "daily-agenda";
                "match:class" = "^com\\.mitchellh\\.ghostty$";
                "match:title" = "^Today$";
                float = true;
                center = true;
                size = "760 460";
              }
              {
                name = "newrelic-brief";
                "match:class" = "^com\\.mitchellh\\.ghostty$";
                "match:title" = "^New Relic$";
                float = true;
                center = true;
                size = "940 640";
              }
              {
                name = "daily-notes";
                "match:class" = "^com\\.mitchellh\\.ghostty$";
                "match:title" = "^Today's notes$";
                float = true;
                center = true;
                size = "1000 700";
              }
              {
                name = "screensaver";
                "match:class" = "^org\\.omarchy\\.screensaver$";
                float = true;
                fullscreen = true;
              }
              {
                name = "webcam-overlay";
                "match:class" = "^WebcamOverlay$";
                float = true;
                pin = true;
                no_initial_focus = true;
              }
              {
                name = "brave-web-apps";
                "match:class" =
                  "^brave-(mail[.]google[.]com|drive[.]google[.]com|docs[.]google[.]com|www[.]youtube[.]com|terminus).*";
                float = true;
                center = true;
                size = "1100 800";
              }
            ]
            ++ map (
              rule:
              {
                inherit (rule) name workspace;
              }
              // lib.optionalAttrs (rule ? class) {
                "match:class" = rule.class;
              }
              // lib.optionalAttrs (rule ? title) {
                "match:title" = rule.title;
              }
            ) settings.workspace.rules;
        };
      };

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
              settings.bar.modulesRight
              ++ lib.optional (builtins.elem hostName [
                "andromeda"
                "foundation"
              ]) "custom/local-ai";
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
              tooltip-format = "{:%A %d %B %Y}";
              on-click = settings.bar.commands.calendar;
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

      # Unqualified Fuzzel launches inherit the same style as explicit menus.
      xdg.configFile."fuzzel/fuzzel.ini".source = fuzzelConfig;
      xdg.configFile."fuzzel/hyprland.ini".source = fuzzelConfig;
      xdg.configFile."satty/config.toml".source = sattyConfig;
      home.activation.screenshotDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run install -d -m 0700 ${lib.escapeShellArg screenshotDirectory}
      '';

      programs.swaylock = lib.mkIf useSwaylock {
        enable = true;
      };
      # Swaylock has no include directive; read the active theme on each lock.
      xdg.configFile."swaylock/config" = lib.mkIf config.programs.swaylock.enable {
        source = config.lib.file.mkOutOfStoreSymlink (themeFile "swaylock.conf");
      };

      # Theme hyprlock.conf is sourced for $theme_* only. Do not also let that
      # file declare background or input-field: Hyprlock adds a widget per block.
      programs.hyprlock = {
        enable = !useSwaylock;
        settings = {
          source = themeFile "hyprlock.conf";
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

      xdg.configFile."omarchy/branding/screensaver.txt".source = ../config/hyprland/screensaver.txt;

      xdg.configFile."mako/config".text = ''
        include=${themeFile "mako.conf"}
        width=${toString settings.notifications.width}
        anchor=${settings.notifications.anchor}
        default-timeout=${toString settings.notifications.timeoutMs}
        layer=overlay
        icons=1
        max-visible=5
      '';

      xdg.dataFile."theme-menu/omarchy-LICENSE".source = omarchy.license;

      systemd.user.services.hypr-dock-displays = lib.mkIf isFoundation {
        Unit = {
          Description = "Switch Foundation to external displays when docked";
          PartOf = [ "hyprland-session.target" ];
          After = [ "hyprland-session.target" ];
          ConditionEnvironment = "HYPRLAND_INSTANCE_SIGNATURE";
        };
        Service = {
          ExecStart = "${dockDisplays}/bin/hypr-dock-displays";
          Restart = "always";
          RestartSec = 2;
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };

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

      systemd.user.services.waybar = {
        Unit = {
          Description = "Waybar for the Hyprland session";
          PartOf = [ "hyprland-session.target" ];
          After = [ "hyprland-session.target" ];
          ConditionEnvironment = "WAYLAND_DISPLAY";
        };
        Service = {
          ExecStartPre = "${themeSeed}/bin/hypr-theme-seed";
          ExecStart = "${pkgs.waybar}/bin/waybar";
          ExecReload = "${pkgs.coreutils}/bin/kill -SIGUSR2 $MAINPID";
          Restart = "on-failure";
          RestartSec = 2;
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };

      # Mako no longer owns the notification bus. The unit stays defined so
      # activation removes the old start, and it cannot launch beside Omapager.
      systemd.user.services.mako = {
        Unit = {
          Description = "Retired notification daemon";
          ConditionPathExists = "/var/empty/mako-retired";
        };
        Service.ExecStart = "${pkgs.coreutils}/bin/false";
        Install.WantedBy = lib.mkForce [ ];
      };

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

      # Authentication is the themed prompt inside hyprland-panels. Do not
      # start hyprpolkitagent as well: polkit accepts only one agent.

    }
  );
}
