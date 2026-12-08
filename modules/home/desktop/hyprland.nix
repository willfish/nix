{
  config,
  lib,
  pkgs,
  hostTheme,
  hyprMenuPrograms,
  ...
}:
let
  settings = import ../../../home/config/hyprland/settings.nix;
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
  inherit (config.desktop) allAudioDevices;
  audioControls = pkgs.local.audio-controls;
  omarchy = import ./themes/omarchy.nix { inherit lib pkgs; };
  catalogue = import ./themes/palettes.nix;
  themeRender = import ./themes/hyprland.nix { inherit lib; };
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
      for name in hyprland.conf fuzzel.ini walker.css waybar.css hyprlock.conf swaylock.conf gtk.css colors.toml shell.toml; do
        if [ ! -s "$state/$name" ]; then
          install -m 0644 ${themeFallback}/"$mode/$name" "$state/$name"
        fi
      done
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
  qconsole = pkgs.writeShellApplication {
    name = "hypr-qconsole";
    runtimeInputs = [
      pkgs.ghostty
      pkgs.hyprland
      pkgs.jq
    ];
    text = ''
      monitors=$(hyprctl monitors -j)
      clients=$(hyprctl clients -j)
      read -r width height < <(jq -r '
        (map(select(.focused))[0] // .[0])
        | (((if (.transform % 2) == 0 then .width else .height end) / .scale) | floor) as $w
        | (((if (.transform % 2) == 0 then .height else .width end) / .scale) | floor) as $h
        | "\($w) \($h)"
      ' <<<"$monitors")
      count=$(jq '[.[] | select(.workspace.name == "special:qconsole" and (.floating | not))] | length' <<<"$clients")
      visible=$(jq -r '(map(select(.focused))[0] // .[0]).specialWorkspace.name // ""' <<<"$monitors")
      h=$((height / 2))
      bottom=$((height - h))
      if (( count <= 1 )); then
        w=$((h * 2))
        max_w=$((width - 80))
        if (( w > max_w )); then
          w=$max_w
        fi
        side=$(((width - w) / 2))
        if (( side < 20 )); then
          side=20
        fi
      else
        side=20
      fi
      hyprctl keyword workspace "special:qconsole, gapsin:0, gapsout:0 $side $bottom $side, bordersize:0" >/dev/null
      hyprctl dispatch togglespecialworkspace qconsole >/dev/null
      if [[ $visible != "special:qconsole" && $count -eq 0 ]]; then
        hyprctl dispatch exec '[workspace special:qconsole] ghostty --class=com.william.qconsole' >/dev/null
      fi
    '';
  };
  workspaceBinds = lib.concatMap (n: [
    "${settings.bindings.workspaceMod}, ${toString n}, Switch to workspace ${toString n}, workspace, ${toString n}"
    "${settings.bindings.workspaceMoveMod}, ${toString n}, Move window to workspace ${toString n}, movetoworkspace, ${toString n}"
  ]) (lib.genList (i: i + 1) settings.workspaces);
  dictationBinds = lib.optionals (config.programs.hex.enable or false) settings.bindings.dictation;
  colourFields = {
    "col.active_border" = "$theme_active_border";
    "col.inactive_border" = "$theme_inactive_border";
  };
  shadowColours = lib.filterAttrs (_: value: value != null) {
    color = settings.appearance.colors.shadow;
    color_inactive = settings.appearance.colors.shadowInactive;
  };
in
{
  options.desktop.dockDisplays = lib.mkEnableOption "disabling the built-in display while an external display is connected";

  config = {
    _module.args.hyprTheme = {
      file = themeFile;
      seed = themeSeed;
    };

    home.packages = [
      openApp
      qconsole
      themeSeed
      pkgs.brightnessctl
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
        ++ lib.optionals config.desktop.dockDisplays [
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
          extend_border_grab_area = 8;
          hover_icon_on_border = true;
        }
        // colourFields;
        decoration = {
          active_opacity = settings.appearance.activeOpacity;
          inactive_opacity = settings.appearance.inactiveOpacity;
          dim_special = 0.6;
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
        # Omarchy 4.6 crisp animations: 20% snappier easeOutQuint curves, instant
        # workspace switches, and slide-down special workspace for Quake console.
        animations = {
          enabled = true;
          bezier = [
            "easeOutQuint,0.23,1,0.32,1"
            "easeInOutCubic,0.65,0.05,0.36,1"
            "linear,0,0,1,1"
            "almostLinear,0.5,0.5,0.75,1.0"
            "quick,0.15,0,0.1,1"
          ];
          animation = [
            "global, 1, 8, default"
            "border, 1, 4.3, easeOutQuint"
            "windows, 1, 3.8, easeOutQuint"
            "windowsIn, 1, 3.3, easeOutQuint, popin 87%"
            "windowsOut, 1, 1.2, linear, popin 87%"
            "fadeIn, 1, 1.4, almostLinear"
            "fadeOut, 1, 1.2, almostLinear"
            "fade, 1, 2.4, quick"
            "layers, 1, 3.0, easeOutQuint"
            "layersIn, 1, 3.2, easeOutQuint, fade"
            "layersOut, 1, 1.2, linear, fade"
            "fadeLayersIn, 1, 1.4, almostLinear"
            "fadeLayersOut, 1, 1.1, almostLinear"
            "workspaces, 0"
            "monitorAdded, 0"
            "specialWorkspaceIn, 1, 3, easeOutQuint, slide top"
            "specialWorkspaceOut, 1, 2, easeOutQuint, slide bottom"
          ];
        };
        dwindle = {
          preserve_split = settings.window.preserveSplit;
          force_split = 2;
        };
        binds.hide_special_on_workspace_change = true;
        render.cm_auto_hdr = 0;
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
          sync_gsettings_theme = false;
        };
        input = {
          kb_layout = settings.window.keyboardLayout;
          follow_mouse = if settings.window.focusFollowsCursor then 1 else 0;
          touchpad = {
            natural_scroll = settings.window.naturalScroll;
            clickfinger_behavior = true;
            scroll_factor = 0.4;
          };
        };
        gesture = [
          "3, horizontal, workspace"
          "3, up, special, qconsole"
          "3, down, dispatcher, exec, hypr-launcher"
          "4, left, dispatcher, movetoworkspace, r-1"
          "4, right, dispatcher, movetoworkspace, r+1"
          "4, down, fullscreen"
        ];
        misc = {
          disable_hyprland_logo = true;
          force_default_wallpaper = 0;
          mouse_move_enables_dpms = true;
          key_press_enables_dpms = true;
          focus_on_activate = true;
          on_focus_under_fullscreen = 1;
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
            "SUPER SHIFT, R, Presentations, exec, ${hyprMenuPrograms.presentations}/bin/hypr-presentations"
            "SUPER, V, Screenrecording, exec, ${hyprMenuPrograms.record}/bin/hypr-record"
            "SUPER ALT, V, Screenrecording with camera, exec, ${hyprMenuPrograms.record}/bin/hypr-record face"
            "SUPER CTRL, V, Video message, exec, ${hyprMenuPrograms.record}/bin/hypr-record camera"
          ]
          ++ workspaceBinds
          ++ dictationBinds;
        inherit (settings.bindings) bindr bindm bindle;
        windowrule =
          map (rule: {
            inherit (rule) name float;
            "match:class" = rule.class;
          }) settings.floating.rules
          ++ [
            {
              name = "ghostty-opacity-scroll";
              "match:class" = "^(com\\.mitchellh\\.ghostty|com\\.william\\.qconsole)$";
              opacity = "0.94 0.88";
              scroll_touchpad = 0.2;
            }
            {
              name = "nautilus-opacity";
              "match:class" = "^org\\.gnome\\.Nautilus$";
              opacity = "0.95 0.90";
            }
            {
              name = "qconsole-workspace";
              "match:class" = "^com\\.william\\.qconsole$";
              workspace = "special:qconsole";
            }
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
    xdg.dataFile."theme-menu/omarchy-LICENSE".source = omarchy.license;

    systemd.user.services.hypr-dock-displays = lib.mkIf config.desktop.dockDisplays {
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
    # Authentication is the themed prompt in the desktop panels. Do not
    # start hyprpolkitagent as well: polkit accepts only one agent.
  };
}
