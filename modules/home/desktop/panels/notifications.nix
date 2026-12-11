{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  settings = import ../../../../home/config/hyprland/settings.nix;
  omarchySource = import ../themes/omarchy-source.nix;
  centerSrc = upstreamSources.omarchyNotificationCenter;
  githubIcon = pkgs.fetchurl {
    url = "https://github.githubassets.com/images/modules/logos_page/GitHub-Mark.png";
    hash = "sha256-bW73vt4EFrbr7iAUvlhSV2286JI1/hbqXETtAb1SITI=";
  };
  whatsappIcon = pkgs.fetchurl {
    url = "https://upload.wikimedia.org/wikipedia/commons/6/6b/WhatsApp.svg";
    hash = "sha256-3WpNssOUyhGqirCHNp8vUKEub4dOSdt7HVYJ0Kj7KMo=";
  };
  claimBus = pkgs.writeShellApplication {
    name = "hypr-notifications-claim-bus";
    runtimeInputs = [
      pkgs.gawk
      pkgs.gnused
      pkgs.procps
      pkgs.systemd
    ];
    text = ''
      owner=$(busctl --user status org.freedesktop.Notifications 2>/dev/null | sed -n 's/^PID=//p' | head -n 1 || true)
      if [[ -z ''${owner:-} ]]; then
        exit 0
      fi
      comm=$(ps -p "$owner" -o comm= 2>/dev/null || true)
      case "$comm" in
        mako | .mako-wrapped) ;;
        quickshell | .quickshell-wra)
          cmdline=$(tr '\0' ' ' </proc/"$owner"/cmdline 2>/dev/null || true)
          [[ $cmdline == *omapager-shell* ]] || exit 0
          systemctl --user stop omapager.service 2>/dev/null || true
          ;;
        *) exit 0 ;;
      esac
      mapfile -t units < <(systemctl --user list-units --all --no-legend 'dbus-*org.freedesktop.Notifications@*' | awk '{print $1}')
      if (( ''${#units[@]} )); then
        systemctl --user stop -- "''${units[@]}" || true
      fi
      if kill -0 "$owner" 2>/dev/null; then
        kill "$owner" || true
        for _ in {1..20}; do
          kill -0 "$owner" 2>/dev/null || break
          sleep 0.1
        done
      fi
    '';
  };
  herdrFocusPackage = pkgs.local.herdr-notification-focus;
  herdrFocus = pkgs.writeShellApplication {
    name = "herdr-notification-focus";
    runtimeInputs = [ pkgs.hyprland ];
    text = ''
      exec ${herdrFocusPackage}/bin/herdr-notification-focus "$@"
    '';
  };
  focusApp = pkgs.writeShellApplication {
    name = "omarchy-hyprland-focus-app";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
    ];
    text = ''
      app=''${1:-}
      [[ -n $app ]] || exit 1
      address=$(
        hyprctl clients -j 2>/dev/null |
          jq -r --arg pattern "$app" \
            'def matches($value): ($value // "") | test($pattern; "i");
             sort_by(.focusHistoryID) |
             first(
               (.[] | select(matches(.class))),
               (.[] | select(.initialClass == "org.omarchy.agent" and matches(.initialTitle)))
             ).address // empty'
      )
      [[ -n $address ]] || exit 1
      hyprctl dispatch focuswindow "address:$address" >/dev/null
    '';
  };
  notificationSend = pkgs.writeShellApplication {
    name = "omarchy-notification-send";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      exec ${pkgs.bash}/bin/bash ${omarchySource}/bin/omarchy-notification-send "$@"
    '';
  };
  omarchyHelpers = pkgs.runCommand "omarchy-notifications-helpers" { } ''
    mkdir -p "$out/bin" "$out/default"
    cp -r ${omarchySource}/default/i18n "$out/default/"
    ln -s ${focusApp}/bin/omarchy-hyprland-focus-app "$out/bin/omarchy-hyprland-focus-app"
    ln -s ${notificationSend}/bin/omarchy-notification-send "$out/bin/omarchy-notification-send"
  '';
  patchTools = pkgs.buildPackages.local.omapager-tools.override { withIcons = false; };
  herdrSnippet = ''
    function herdrToast(row) {
      var summary = String(row && row.summary || "")
      var body = String(row && row.body || "")
      var app = String(row && row.app || "").toLowerCase()
      var icon = String(row && row.appIcon || "").toLowerCase()
      var ghostty = summary === "Ghostty" || app.indexOf("ghostty") >= 0 || icon.indexOf("ghostty") >= 0
      if (!ghostty) return false
      var text = summary + "\n" + body
      return text.indexOf("finished:") >= 0 || text.indexOf("needs attention:") >= 0
    }

    function herdrFocus(command, row) {
      Quickshell.execDetached([
        "${herdrFocus}/bin/herdr-notification-focus",
        command,
        "--summary", String(row.summary || ""),
        "--body", String(row.body || ""),
        "--ts", String(row.ts || ""),
        "--pid", String(row.senderPid || "")
      ])
    }

    function rememberHerdrTarget(row) {
      if (herdrToast(row)) herdrFocus("remember", row)
    }

    function openHerdrTarget(row) {
      if (!herdrToast(row)) return false
      herdrFocus("open", row)
      return true
    }
  '';
  bundle =
    pkgs.runCommand "hypr-notifications-shell"
      {
        nativeBuildInputs = [
          patchTools
          pkgs.bash
        ];
      }
      ''
        mkdir -p "$out/shell/notifications" "$out/shell/center" "$out/shell/Commons" "$out/shell/Ui"
        cp -r ${omarchySource}/shell/Commons/. "$out/shell/Commons/"
        cp -r ${omarchySource}/shell/Ui/. "$out/shell/Ui/"
        chmod -R u+w "$out"
        omapager-prepare-shell "$out"
        cp ${../../../../home/config/hyprland/notifications/shell.qml} "$out/shell/shell.qml"

        # First-party Omarchy notifications v2.0.0.
        cp -a ${omarchySource}/shell/plugins/notifications/. "$out/shell/notifications/"
        chmod -R u+w "$out/shell/notifications"
        substituteInPlace "$out/shell/notifications/Service.qml" \
          --replace-fail \
            "Hyprland.dispatch('hl.dsp.focus({window = hl.get_window(\"address:' + win.address + '\")})')" \
            "Hyprland.dispatch('focuswindow address:' + win.address)" \
          --replace-fail \
            "row.groupKey = Markup.regroup(row)" \
            "row.groupKey = Markup.regroup(row); rememberHerdrTarget(row)" \
          --replace-fail \
            "function activate(key, instant) {" \
            ${lib.escapeShellArg "${herdrSnippet}\n  function activate(key, instant) {"} \
          --replace-fail \
            "    if (!handled && row) {" \
            ${lib.escapeShellArg "    if (!handled && row && openHerdrTarget(row)) {\n      // The helper focuses the Herdr pane before raising Ghostty.\n    } else if (!handled && row) {"}
        {
          echo 'module Notifications'
          for qml in "$out/shell/notifications"/*.qml; do
            base=$(basename "$qml" .qml)
            echo "$base 1.0 $base.qml"
          done
        } > "$out/shell/notifications/qmldir"

        # Community Notification Center archive drawer (jankeesvw.notification-center).
        cp -a ${centerSrc}/. "$out/shell/center/"
        chmod -R u+w "$out/shell/center"
        rm -rf \
          "$out/shell/center/.git" \
          "$out/shell/center/tests" \
          "$out/shell/center/screenshots" \
          "$out/shell/center/preview.png"
        # Panel.qml binds directly to host.serviceFor("omarchy.notifications") in-process.
        # Disable the fallback external omarchy-shell DND polling in Service.qml.
        substituteInPlace "$out/shell/center/Service.qml" \
          --replace-fail "if (!dndProc.running) dndProc.running = true" "return" \
          --replace-fail "    running: true" "    running: false"
        # Hyprland 0.55 hyprlang getoption returns .int instead of .bool.
        substituteInPlace "$out/shell/center/Panel.qml" \
          --replace-fail "root.blurred = JSON.parse(text).bool === true" \
            "var parsedBlur = JSON.parse(text); root.blurred = parsedBlur.bool === true || parsedBlur.int === 1"
        {
          echo 'module NotificationCenter'
          for qml in "$out/shell/center"/*.qml; do
            base=$(basename "$qml" .qml)
            echo "$base 1.0 $base.qml"
          done
        } > "$out/shell/center/qmldir"
        patchShebangs "$out/shell/center/bin"
      '';
  shell = pkgs.writeShellApplication {
    name = "hypr-notifications-shell";
    runtimeInputs = [
      pkgs.bash
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.hyprland
      pkgs.inotify-tools
      pkgs.jq
      pkgs.quickshell
      pkgs.wl-clipboard
      pkgs.xdg-utils
      focusApp
      notificationSend
    ];
    text = ''
      config_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/hypr-notifications"
      install -d -m 700 -- "$config_dir"
      export HYPR_CONTROLS_THEME=${lib.escapeShellArg "${config.xdg.stateHome}/theme-menu/active"}
      export HYPR_NOTIFICATIONS_SETTINGS=$config_dir/settings.json
      export HYPR_NOTIFICATIONS_BAR=${
        lib.escapeShellArg (
          builtins.toJSON {
            inherit (settings.bar) position width;
            font = settings.appearance.monoFont;
          }
        )
      }
      export OMARCHY_PATH=${omarchyHelpers}
      export OMARCHY_MENU_FONT=${lib.escapeShellArg settings.appearance.monoFont}
      exec quickshell --no-color --path ${bundle}/shell
    '';
  };
  launcher = pkgs.writeShellApplication {
    name = "hypr-notifications";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.hyprland
      pkgs.jq
      pkgs.libnotify
      pkgs.quickshell
      pkgs.systemd
    ];
    text = ''
      action=''${1:-panel}
      if [[ $action == status ]]; then
        raw=$(quickshell ipc --path ${bundle}/shell call notifications-host status 2>/dev/null || true)
        [[ -n $raw ]] || exit 1
        printf '%s\n' "$raw" | jq -ce 'fromjson? // . | select(type == "object" and (.dnd | type == "boolean"))'
        exit $?
      fi
      systemctl --user is-active --quiet hyprland-session.target || {
        echo 'Notifications require an active Hyprland session.' >&2
        exit 1
      }
      systemctl --user start hypr-notifications.service
      for _ in {1..40}; do
        if quickshell ipc --path ${bundle}/shell show 2>/dev/null | grep -q notifications; then
          case "$action" in
            dnd)
              exec quickshell ipc --path ${bundle}/shell call notifications toggleDnd
              ;;
            act)
              exec quickshell ipc --path ${bundle}/shell call notifications act
              ;;
            dismiss-one)
              exec quickshell ipc --path ${bundle}/shell call notifications dismissOne
              ;;
            dismiss-all)
              exec quickshell ipc --path ${bundle}/shell call notifications dismissAll
              ;;
            replay)
              exec quickshell ipc --path ${bundle}/shell call notifications showHistory
              ;;
            keyboard)
              exec quickshell ipc --path ${bundle}/shell call notifications keyboard
              ;;
            panel)
              cursor=$(hyprctl -j cursorpos)
              mapfile -t anchor < <(hyprctl -j monitors | jq -r --argjson p "$cursor" '
                . as $monitors |
                [.[] |
                  ((if .transform % 2 == 0 then .width else .height end) / .scale) as $w |
                  ((if .transform % 2 == 0 then .height else .width end) / .scale) as $h |
                  select($p.x >= .x and $p.x < .x + $w and
                         $p.y >= .y and $p.y < .y + $h)] |
                (.[0] // ($monitors | map(select(.focused))[0]) // $monitors[0]) |
                .name, ($p.x - .x), ($p.y - .y)')
              exec quickshell ipc --path ${bundle}/shell call notifications-host toggle \
                "''${anchor[@]}"
              ;;
            *)
              echo 'Usage: hypr-notifications [panel|status|dnd|act|dismiss-one|dismiss-all|replay|keyboard]' >&2
              exit 2
              ;;
          esac
        fi
        sleep 0.1
      done
      notify-send 'Notifications' 'The notification daemon could not start.'
      exit 1
    '';
  };
  status = pkgs.writeShellApplication {
    name = "hypr-notification-status";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.quickshell
    ];
    text = ''
      raw=$(quickshell ipc --path ${bundle}/shell call notifications-host status 2>/dev/null || true)
      dnd=$(printf '%s' "$raw" | jq -r 'fromjson? // . | .dnd // false' 2>/dev/null || echo false)
      unread=$(printf '%s' "$raw" | jq -r 'fromjson? // . | .unread // 0' 2>/dev/null || echo 0)
      icon="󰂚"
      class="idle"
      tooltip="Notifications"
      if [[ $dnd == true ]]; then
        icon="󰂛"
        class="quiet"
        if (( unread > 0 )); then
          tooltip="Do Not Disturb · $unread unread"
        else
          tooltip="Do Not Disturb"
        fi
      elif (( unread > 0 )); then
        class="unread"
        tooltip="$unread unread notification$( (( unread == 1 )) || printf s )"
      fi
      jq -nc --arg text "$icon" --arg tooltip "$tooltip" --arg class "$class" \
        '{text:$text, tooltip:$tooltip, class:$class}'
    '';
  };
  githubWatch = pkgs.local.github-notification-watch;
in
{
  config = {
    _module.args.hyprNotifications = {
      inherit notificationSend focusApp;
    };

    home.packages = [
      launcher
      status
      notificationSend
      focusApp
      githubWatch
    ];
    xdg.dataFile."icons/hicolor/512x512/apps/github.png".source = githubIcon;
    xdg.dataFile."icons/hicolor/scalable/apps/whatsapp.svg".source = whatsappIcon;
    xdg.dataFile."applications/github-notifications.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=GitHub
      Icon=github
      NoDisplay=true
    '';
    xdg.dataFile."dbus-1/services/org.freedesktop.Notifications.service".text = ''
      [D-BUS Service]
      Name=org.freedesktop.Notifications
      Exec=${shell}/bin/hypr-notifications-shell
      SystemdService=hypr-notifications.service
    '';
    systemd.user.services.hypr-notifications = {
      Unit = {
        Description = "Omarchy notifications and Notification Center";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
        Conflicts = [
          "mako.service"
          "omapager.service"
        ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
        StartLimitIntervalSec = 30;
        StartLimitBurst = 3;
      };
      Service = {
        ExecStartPre = "${claimBus}/bin/hypr-notifications-claim-bus";
        ExecStart = "${shell}/bin/hypr-notifications-shell";
        Restart = "on-failure";
        RestartSec = 2;
        MemoryLow = "128M";
        ManagedOOMPreference = "avoid";
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
    systemd.user.services.github-notifications = {
      Unit = {
        Description = "Desktop alerts for new GitHub notifications";
        PartOf = [ "hyprland-session.target" ];
        After = [
          "hyprland-session.target"
          "hypr-notifications.service"
        ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${githubWatch}/bin/github-notification-watch";
        TimeoutStartSec = "3min";
      };
    };
    systemd.user.timers.github-notifications = {
      Unit = {
        Description = "Poll GitHub notifications";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
      };
      Timer = {
        OnActiveSec = "10s";
        OnUnitInactiveSec = "60s";
        AccuracySec = "1s";
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
