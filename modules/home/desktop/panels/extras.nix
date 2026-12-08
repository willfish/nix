{
  config,
  lib,
  pkgs,
  panelShell,
  hyprNotifications,
  ...
}:
let
  source = import ../themes/omarchy-source.nix;
  inherit (config.desktop) allAudioDevices;
  audioControls = pkgs.local.audio-controls;
  # Real upstream Omarchy helpers adapted for NixOS + Hyprland 0.55 hyprlang.
  omarchyI18n = pkgs.runCommand "omarchy-i18n" { } ''
    mkdir -p "$out/bin"
    install -m755 ${source}/bin/omarchy-i18n "$out/bin/omarchy-i18n"
    patchShebangs "$out/bin/omarchy-i18n"
  '';
  omarchyOsd = pkgs.writeShellApplication {
    name = "omarchy-osd";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      omarchyI18n
      panelShell
    ];
    text = ''
      export OMARCHY_PATH=${source}
      exec ${pkgs.bash}/bin/bash ${source}/bin/omarchy-osd "$@"
    '';
  };
  # Volume/mic/brightness hardware keybind helper with instant Omarchy OSD pills.
  osdControl = pkgs.writeShellApplication {
    name = "hypr-osd-control";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.jq
      pkgs.wireplumber
      pkgs.brightnessctl
      pkgs.playerctl
      omarchyOsd
    ]
    ++ lib.optional allAudioDevices audioControls;
    text = ''
      action=''${1:-}
      read_wpctl_vol() {
        local target=$1 line vol muted=0
        line=$(wpctl get-volume "$target" 2>/dev/null || true)
        [[ $line == *MUTED* ]] && muted=1
        vol=$(awk '{ printf "%d", ($2 * 100 + 0.5) }' <<<"$line" 2>/dev/null || echo 0)
        printf '%s %s\n' "$vol" "$muted"
      }
      read_all_vol() {
        local kind=$1 state vol muted
        state=$(hypr-audio-controls state 2>/dev/null || true)
        vol=$(jq -r --arg k "$kind" '((.[$k].volume // 0) * 100 | round)' <<<"$state" 2>/dev/null || echo 0)
        muted=$(jq -r --arg k "$kind" 'if .[$k].muted then 1 else 0 end' <<<"$state" 2>/dev/null || echo 0)
        printf '%s %s\n' "$vol" "$muted"
      }
      case "$action" in
        vol-up | vol-down | vol-mute)
          ${
            if allAudioDevices then
              ''
                case "$action" in
                  vol-up) hypr-audio-controls output volume 5%+ ;;
                  vol-down) hypr-audio-controls output volume 5%- ;;
                  vol-mute) hypr-audio-controls output mute toggle ;;
                esac
                read -r vol muted < <(read_all_vol output)
              ''
            else
              ''
                case "$action" in
                  vol-up) wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ ;;
                  vol-down) wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- ;;
                  vol-mute) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ;;
                esac
                read -r vol muted < <(read_wpctl_vol @DEFAULT_AUDIO_SINK@)
              ''
          }
          if (( muted )); then
            omarchy-osd -i volume-muted -m "Muted"
          else
            omarchy-osd -i volume -p "$vol"
          fi
          ;;
        mic-mute)
          ${
            if allAudioDevices then
              ''
                hypr-audio-controls input mute toggle
                read -r _ muted < <(read_all_vol input)
              ''
            else
              ''
                wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
                read -r _ muted < <(read_wpctl_vol @DEFAULT_AUDIO_SOURCE@)
              ''
          }
          if (( muted )); then
            omarchy-osd -i mic-muted -m "Mic muted"
          else
            omarchy-osd -i mic -m "Mic live"
          fi
          ;;
        brightness-up | brightness-down)
          if [[ $action == brightness-up ]]; then
            out=$(brightnessctl -e4 -n2 -m set 5%+ 2>/dev/null || true)
          else
            out=$(brightnessctl -e4 -n2 -m set 5%- 2>/dev/null || true)
          fi
          pct=$(awk -F, '{ gsub(/%/, "", $4); print $4 }' <<<"$out" 2>/dev/null || true)
          if [[ $pct =~ ^[0-9]+$ ]]; then
            omarchy-osd -i brightness -p "$pct"
          fi
          ;;
        media-play | media-next | media-prev)
          case "$action" in
            media-play)
              playerctl play-pause || true
              sleep 0.1
              state=$(playerctl status 2>/dev/null || true)
              title=$(playerctl metadata --format '{{title}}' 2>/dev/null || true)
              if [[ $state == Playing ]]; then
                omarchy-osd -i media-play -m "''${title:-Playing}"
              else
                omarchy-osd -i media-pause -m "''${title:-Paused}"
              fi
              ;;
            media-next)
              playerctl next || true
              sleep 0.25
              title=$(playerctl metadata --format '{{title}}' 2>/dev/null || true)
              omarchy-osd -i media-next -m "''${title:-Next track}"
              ;;
            media-prev)
              playerctl previous || true
              sleep 0.25
              title=$(playerctl metadata --format '{{title}}' 2>/dev/null || true)
              omarchy-osd -i media-prev -m "''${title:-Previous track}"
              ;;
          esac
          ;;
        *)
          echo 'Usage: hypr-osd-control vol-up|vol-down|vol-mute|mic-mute|brightness-up|brightness-down|media-play|media-next|media-prev' >&2
          exit 2
          ;;
      esac
    '';
  };
  # Power & battery helpers.
  powerHelpers = pkgs.runCommand "omarchy-power-helpers" { } ''
    mkdir -p "$out/bin"
    for name in battery-status battery-limit battery-low powerprofiles-list powerprofiles-set; do
      install -m755 ${source}/bin/omarchy-"$name" "$out/bin/omarchy-$name"
    done
    substituteInPlace "$out/bin/omarchy-battery-low" \
      --replace-fail 'omarchy-hook battery-low "$level"' ':'
    patchShebangs "$out/bin"
  '';
  # Wi-Fi QR sharing helpers.
  wifiQrHelpers = pkgs.runCommand "omarchy-wifiqr-helpers" { } ''
    mkdir -p "$out/bin"
    install -m755 ${source}/bin/omarchy-network-qr "$out/bin/omarchy-network-qr"
    install -m755 ${source}/bin/omarchy-network-password "$out/bin/omarchy-network-password"
    patchShebangs "$out/bin"
  '';
  # Monitor helpers adapted for Hyprland 0.55 hyprlang (no Lua `hyprctl eval`).
  monitorLayout = pkgs.writeShellApplication {
    name = "omarchy-hyprland-monitor-layout";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
    ];
    text = ''
      monitors_json=$(hyprctl monitors -j)
      resized_name=""
      resized_scale=""
      resized_mode=""
      resized_transform=""
      if [[ ''${1:-} == "--resized" ]]; then
        resized_name=$2
        ow=''${3%x*} oh=''${3#*x} os=$4
        nw=''${5%x*} nh=''${5#*x} ns=$6
        resized_mode=''${7:-}
        resized_transform=''${8:-}
        resized_scale=$6
        mapfile -t positions < <(jq -r --arg name "$resized_name" \
          --argjson ow "$ow" --argjson oh "$oh" --argjson os "$os" \
          --argjson nw "$nw" --argjson nh "$nh" --argjson ns "$ns" '
          def logical($w; $h; $s; $t): [($w / $s | round), ($h / $s | round)] | if ($t % 2) == 1 then reverse else . end;
          (map(select(.name == $name))[0]) as $m
          | if $m == null then empty else
            logical($ow; $oh; $os; $m.transform // 0) as $old
            | logical($nw; $nh; $ns; $m.transform // 0) as $new
            | [.[] | select((.mirrorOf // "none") == "none")
              | {name,
                 x: (if .name != $name and .x >= $m.x + $old[0] then .x + $new[0] - $old[0] else .x end),
                 y: (if .name != $name and .y >= $m.y + $old[1] then .y + $new[1] - $old[1] else .y end)}]
            | .[] | "\(.name)=\(.x)x\(.y)"
          end' <<<"$monitors_json")
        set -- "''${positions[@]}"
      fi
      (( $# > 0 )) || exit 1
      batch=""
      for arg in "$@"; do
        [[ $arg =~ ^([A-Za-z0-9._-]+)=(-?[0-9]+x-?[0-9]+)$ ]] || exit 1
        name="''${BASH_REMATCH[1]}"
        position="''${BASH_REMATCH[2]}"
        info=$(jq -e -c --arg name "$name" '.[] | select(.name == $name)' <<<"$monitors_json") || exit 1
        mode=$(jq -r '"\(.width)x\(.height)@\(.refreshRate)"' <<<"$info")
        scale=$(jq -r '.scale' <<<"$info")
        transform=$(jq -r '.transform // 0' <<<"$info")
        if [[ $name == "$resized_name" ]]; then
          [[ -n $resized_mode ]] && mode=$resized_mode
          [[ -n $resized_scale ]] && scale=$resized_scale
          [[ -n $resized_transform ]] && transform=$resized_transform
        fi
        rule="$name,$mode,$position,$scale"
        if [[ $transform != 0 ]]; then
          rule+=",transform,$transform"
        fi
        batch+="keyword monitor $rule;"
      done
      hyprctl --batch "$batch" >/dev/null
    '';
  };
  monitorMirror = pkgs.writeShellApplication {
    name = "omarchy-hyprland-monitor-internal-mirror";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.hyprland
      pkgs.jq
    ];
    text = ''
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/toggles"
      flag="$state_dir/internal-monitor-mirror"
      action=''${1:-toggle}
      internal=$(hyprctl monitors all -j | jq -r '.[] | select(.name | test("^(eDP|LVDS|DSI)-")).name' | head -n 1)
      mapfile -t externals < <(hyprctl monitors -j | jq -r '.[] | select(.name | test("^(eDP|LVDS|DSI)-") | not).name')
      case "$action" in
        on)
          [[ -n $internal && ''${#externals[@]} -gt 0 ]] || exit 1
          mkdir -p "$state_dir"
          : >"$flag"
          for ext in "''${externals[@]}"; do
            hyprctl keyword monitor "$ext,preferred,auto,auto,mirror,$internal" >/dev/null
          done
          ;;
        off)
          rm -f "$flag"
          hyprctl reload >/dev/null
          ;;
        toggle)
          if [[ -f $flag ]]; then
            exec "$0" off
          else
            exec "$0" on
          fi
          ;;
      esac
    '';
  };
  monitorToggleEnabled = pkgs.writeShellScriptBin "omarchy-hyprland-toggle-enabled" ''
    [[ -f "''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/toggles/$1" ]]
  '';
  monitorPersist = pkgs.writeShellScriptBin "omarchy-hyprland-monitor-persist" ''
    exit 0
  '';
  displayTextSize = pkgs.writeShellScriptBin "omarchy-display-text-size" ''
    if [[ $# -eq 0 ]]; then
      echo 12
    fi
    exit 0
  '';
  monitorHelpers = pkgs.runCommand "omarchy-monitor-helpers" { } ''
    mkdir -p "$out/bin"
    for name in monitor-state brightness-display brightness-display-ddc hw-display \
      hyprland-monitor-focused hyprland-monitor-laptop hyprland-monitor-focused-apple \
      hyprland-monitor-scaling hyprland-monitor-resolution hyprland-monitor-rotate; do
      install -m755 ${source}/bin/omarchy-"$name" "$out/bin/omarchy-$name"
    done
    substituteInPlace "$out/bin/omarchy-brightness-display" \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })' ''} 'hyprctl dispatch dpms off ' \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })' ''} 'hyprctl dispatch dpms on '
    substituteInPlace "$out/bin/omarchy-hyprland-monitor-scaling" \
      --replace-fail 'hyprctl eval "hl.monitor({ output = \"$active_monitor\", mode = \"$mode\", position = \"auto\", scale = $new_scale })" >/dev/null' \
        'hyprctl keyword monitor "$active_monitor,$mode,auto,$new_scale" >/dev/null'
    substituteInPlace "$out/bin/omarchy-hyprland-monitor-resolution" \
      --replace-fail 'hyprctl eval "hl.monitor({ output = \"$active_monitor\", mode = \"$mode\", position = \"auto\", scale = $scale })" >/dev/null' \
        'hyprctl keyword monitor "$active_monitor,$mode,auto,$scale" >/dev/null'
    substituteInPlace "$out/bin/omarchy-hyprland-monitor-rotate" \
      --replace-fail 'hyprctl eval "hl.monitor({ output = \"$active_monitor\", mode = \"$mode\", position = \"auto\", scale = $scale, transform = $transform })" >/dev/null' \
        'hyprctl keyword monitor "$active_monitor,$mode,auto,$scale,transform,$transform" >/dev/null'
    patchShebangs "$out/bin"
  '';
  # Reminders CLI (uses real upstream omarchy-reminder + systemd-run timers).
  reminderHelper = pkgs.writeShellApplication {
    name = "omarchy-reminder";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.jq
      pkgs.systemd
      omarchyI18n
      hyprNotifications.notificationSend
      panelShell
    ];
    text = ''
      export OMARCHY_PATH=${source}
      exec ${pkgs.bash}/bin/bash ${source}/bin/omarchy-reminder "$@"
    '';
  };
  # Nightlight CLI wrapping the in-shell omarchy.nightlight service.
  nightlightCli = pkgs.writeShellApplication {
    name = "hypr-nightlight";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
      panelShell
    ];
    text = ''
      case "''${1:-toggle}" in
        toggle | enable | disable | status)
          exec omarchy-shell nightlight "''${1:-toggle}"
          ;;
        waybar)
          temp=$(hyprctl hyprsunset temperature 2>/dev/null | tr -dc '0-9' || true)
          if [[ -n $temp ]] && (( temp > 0 && temp < 6000 )); then
            jq -nc --arg t "$temp" '{text:"󰖔", tooltip:("Night Light active (" + $t + "K) · click to disable"), class:"active"}'
          else
            jq -nc '{text:"󰖙", tooltip:"Night Light off · click to enable (4000K)", class:"inactive"}'
          fi
          ;;
        *)
          echo 'Usage: hypr-nightlight [toggle|enable|disable|status|waybar]' >&2
          exit 2
          ;;
      esac
    '';
  };
  # Visual wallpaper picker using Omarchy's image-picker overlay + theme-menu state.
  wallpaperPicker = pkgs.writeShellApplication {
    name = "hypr-wallpaper-picker";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.systemd
      panelShell
    ];
    text = ''
      state="''${XDG_STATE_HOME:-$HOME/.local/state}/theme-menu"
      bg_dir="$state/wallpaper-source/backgrounds"
      if [[ ! -d $bg_dir ]]; then
        echo "No wallpaper directory found at $bg_dir" >&2
        exit 1
      fi
      current=""
      if [[ -r "$state/wallpaper-current" ]]; then
        current="$bg_dir/$(<"$state/wallpaper-current")"
      fi
      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT
      sel="$tmp/selection"
      done_file="$tmp/done"
      payload=$(jq -nc \
        --arg dirs "$bg_dir" \
        --arg selected "$current" \
        --arg selectionFile "$sel" \
        --arg doneFile "$done_file" \
        '{imageDirs:$dirs, selectedImage:$selected, selectionFile:$selectionFile, doneFile:$doneFile, showLabels:true, filterable:true}')
      omarchy-shell -q shell summon omarchy.image-picker "$payload"
      for _ in {1..600}; do
        [[ -e $done_file ]] && break
        sleep 0.1
      done
      if [[ -s $sel ]]; then
        chosen=$(<"$sel")
        if [[ -f $chosen ]]; then
          install -m 0644 -- "$chosen" "$state/active/wallpaper-live.png"
          printf '%s\n' "$(basename -- "$chosen")" >"$state/wallpaper-current"
          systemctl --user restart hypr-wallpaper.service
        fi
      fi
    '';
  };
  # Simple atomic JSON settings helper for Elsewhen / community panels.
  jsonSettingsWriter = pkgs.writeShellApplication {
    name = "hypr-panel-settings-write";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      name=''${1:-}
      raw=''${2:-}
      [[ $name =~ ^[a-z0-9-]+$ ]] || exit 2
      dest="''${XDG_CONFIG_HOME:-$HOME/.config}/hyprland/''${name}-settings.json"
      install -d -m 700 -- "$(dirname "$dest")"
      tmp=$(mktemp "$(dirname "$dest")/.''${name}.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      jq . <<<"$raw" >"$tmp"
      chmod 600 "$tmp"
      mv -f "$tmp" "$dest"
    '';
  };
  install = ''
    cp -r ${source}/shell/plugins/osd "$out/shell/plugins/"
    cp -r ${source}/shell/plugins/reminders "$out/shell/plugins/"
    cp -r ${source}/shell/plugins/image-picker "$out/shell/plugins/imagepicker"
    mkdir -p "$out/shell/plugins/services"
    cp -r ${source}/shell/plugins/services/media "$out/shell/plugins/services/"
    cp -r ${source}/shell/plugins/services/battery "$out/shell/plugins/services/"
    cp -r ${source}/shell/plugins/services/nightlight "$out/shell/plugins/services/"
    for panel in power monitor wifiqr elsewhen; do
      cp -r ${source}/shell/plugins/panels/"$panel" "$out/shell/plugins/panels/"
    done
    chmod -R u+w "$out/shell/plugins"
    # Nightlight: spawn hyprsunset directly without uwsm-app/omarchy-runs-hyprsunset.
    substituteInPlace "$out/shell/plugins/services/nightlight/Service.qml" \
      --replace-fail 'omarchy-runs-hyprsunset || { setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & sleep 1; }; ' \
        'pgrep -x hyprsunset >/dev/null 2>&1 || { setsid hyprsunset >/dev/null 2>&1 & sleep 0.5; }; '
    # Image picker: resolve list.sh relative to the bundled plugin directory.
    substituteInPlace "$out/shell/plugins/imagepicker/ImagePicker.qml" \
      --replace-fail 'return omarchyPath + "/shell/plugins/image-picker/" + name' \
        'return Qt.resolvedUrl(name).toString().replace(/^file:\/\//, "")'
    patchShebangs "$out/shell/plugins/imagepicker/list.sh"
    patch --batch -d "$out" -p1 < ${../../../../home/config/hyprland/controls/monitor-aspect.patch}
  '';
  runtimeInputs = [
    pkgs.brightnessctl
    pkgs.ddcutil
    pkgs.hyprland
    pkgs.hyprsunset
    pkgs.power-profiles-daemon
    pkgs.procps
    pkgs.python3
    pkgs.qrencode
    pkgs.upower
    omarchyI18n
    omarchyOsd
    powerHelpers
    wifiQrHelpers
    monitorHelpers
    monitorLayout
    monitorMirror
    monitorToggleEnabled
    monitorPersist
    displayTextSize
    reminderHelper
    jsonSettingsWriter
    hyprNotifications.notificationSend
    panelShell
  ];
  environment = ''
    export HYPR_ELSEWHEN_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/elsewhen-settings.json"}
  '';
in
{
  config = {
    _module.args.panelExtras = {
      inherit
        install
        runtimeInputs
        environment
        osdControl
        omarchyOsd
        reminderHelper
        nightlightCli
        wallpaperPicker
        ;
    };

    home.packages = [
      osdControl
      omarchyOsd
      reminderHelper
      nightlightCli
      wallpaperPicker
      pkgs.ddcutil
      pkgs.hyprsunset
      pkgs.qrencode
    ];
  };
}
