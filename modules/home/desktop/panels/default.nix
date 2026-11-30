{
  config,
  lib,
  pkgs,
  panelControls,
  panelCalendarWeather,
  panelEmojis,
  panelArxiv,
  ...
}:
let
  settings = import ../../../../home/config/hyprland/settings.nix;
  source = import ../themes/omarchy-source.nix;
  local = ../../../../home/config/hyprland/controls;
  agents = ../../../../home/config/hyprland/agents;
  # Install into one shell tree before applying the shared NixOS patch.
  bundle = pkgs.runCommand "omarchy-panels" { nativeBuildInputs = [ pkgs.patch ]; } (
    ''
      mkdir -p "$out/shell/plugins/panels/calendar" "$out/shell/plugins/panels/weather"
      cp -r ${source}/shell/Ui ${source}/shell/Commons "$out/shell/"
    ''
    + panelControls.install
    + ''
      # The agents panel shares Elsewhen's row-reordering helpers, not its UI.
      mkdir -p "$out/shell/plugins/panels/elsewhen"
      cp ${source}/shell/plugins/panels/elsewhen/Model.js "$out/shell/plugins/panels/elsewhen/"
    ''
    + panelCalendarWeather.install
    + panelArxiv.install
    + panelEmojis.install
    + ''
      cp -r ${source}/shell/plugins/agents "$out/shell/plugins/"
      chmod -R u+w "$out/shell/plugins/agents"
      cp ${agents}/grok.svg ${agents}/grok-light.svg ${agents}/opencode.svg ${agents}/opencode-light.svg \
        ${agents}/copilot.svg ${agents}/copilot-light.svg ${agents}/antigravity.svg \
        "$out/shell/plugins/agents/assets/"
      cp "$out/shell/plugins/agents/assets/antigravity.svg" \
        "$out/shell/plugins/agents/assets/antigravity-light.svg"
      # Claude's orange mark works in both themes; upstream ships no light copy.
      cp "$out/shell/plugins/agents/assets/claude.svg" \
        "$out/shell/plugins/agents/assets/claude-light.svg"
      # A record's usageNoteText (Copilot's unlimited premium credits) is a dim
      # line under the provider name, beside any limit meters.
      patch --batch -d "$out/shell/plugins/agents" -p1 < ${agents}/usage-note.patch
      patch --batch -d "$out/shell/plugins/agents" -p1 < ${agents}/unavailable.patch
      cp -r ${source}/shell/plugins/polkit "$out/shell/plugins/"
      cp -r ${source}/shell/plugins/menu "$out/shell/plugins/"
      chmod -R u+w "$out"
      printf '%s\n' 'module OmarchyMenu' 'Menu 1.0 Menu.qml' > "$out/shell/plugins/menu/qmldir"
      patch --batch -d "$out" -p1 < ${local}/nixos.patch
    ''
    + panelControls.patchAudio
    + ''
      # Select mode must show before the unused menu catalogue loads.
      substituteInPlace "$out/shell/plugins/menu/Menu.qml" \
        --replace-fail 'cursorActive = mode !== "input"' \
        'cursorActive = mode !== "input"; root.rowsLoaded = true'
    ''
    + panelControls.patchTailscale
    + ''
      cp ${local}/shell.qml "$out/shell/shell.qml"
      cp ${source}/LICENSE "$out/LICENSE"
    ''
  );
  pythonWithGio = pkgs.python3.withPackages (ps: [ ps.pygobject3 ]);
  fileSelect = pkgs.writeShellApplication {
    name = "omarchy-file-select";
    runtimeInputs = [
      pythonWithGio
      pkgs.glib
    ];
    text = ''
      export GI_TYPELIB_PATH="${pkgs.glib}/lib/girepository-1.0''${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}"
      exec ${pythonWithGio}/bin/python3 ${source}/bin/omarchy-file-select "$@"
    '';
  };
  notify = pkgs.writeShellApplication {
    name = "omarchy-notification-send";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      urgency=low
      while [[ $# -gt 0 ]]; do
        case "$1" in
          -u | --urgency)
            urgency=$2
            shift 2
            ;;
          -g | --glyph)
            shift 2
            ;;
          *) break ;;
        esac
      done
      headline=
      description=
      [[ $# -ge 1 ]] || exit 2
      headline=$1
      shift
      if [[ $# -gt 0 && $1 != -* ]]; then
        description=$1
      fi
      exec notify-send -a Tailscale -u "$urgency" -- "$headline" "$description"
    '';
  };
  tailscaleSend = pkgs.writeShellApplication {
    name = "omarchy-tailscale-send";
    runtimeInputs = [
      pkgs.local.tailscale
      pkgs.coreutils
      fileSelect
      notify
    ];
    text = lib.removePrefix "#!/bin/bash\n" (builtins.readFile "${source}/bin/omarchy-tailscale-send");
  };
  browser = pkgs.writeShellApplication {
    name = "omarchy-launch-browser";
    runtimeInputs = [ pkgs.xdg-utils ];
    text = ''exec xdg-open "$@"'';
  };
  laptopClosed = pkgs.writeShellApplication {
    name = "omarchy-hw-laptop-closed";
    runtimeInputs = [ pkgs.gnugrep ];
    text = ''
      for state in /proc/acpi/button/lid/*/state; do
        [ -r "$state" ] || continue
        grep -q closed "$state" && exit 0
      done
      exit 1
    '';
  };
  # Reviewed collectors only. The pinned panel watches their JSON records.
  # Codex and Grok use Pi's OAuth logins; OpenCode Go uses Pi's stored key.
  # Claude reads Claude Code's login without refreshing or copying credentials.
  # Omarchy's installer, plugin loader, and agent launcher stay out.
  agentUpdate = pkgs.writeShellScript "omarchy-agent-usage-update" ''
    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
    export OMARCHY_PATH=$(CDPATH= cd -- "$here/.." && pwd)
    export PATH="${antigravityUsage}/bin:${pkgs.jq}/bin:${pkgs.bash}/bin:$PATH"
    usage="''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/usage"
    mkdir -p "$usage"
    chmod 700 "$usage" || true
    ${pkgs.bash}/bin/bash "$OMARCHY_PATH/libexec/omarchy-agent-usage-update" "$@"
    status=$?
    chmod 600 "$usage"/*.json 2>/dev/null || true
    exit $status
  '';
  agentUsage = pkgs.local.agent-usage;
  antigravityUsage = pkgs.writeShellApplication {
    name = "omarchy-antigravity-usage";
    runtimeInputs = [
      pkgs.local.antigravity-cli
      pkgs.coreutils
      pkgs.systemd
    ];
    text = builtins.readFile ../../../../programs/agent-usage/antigravity-usage.sh;
  };
  agentCollectors =
    pkgs.runCommand "omarchy-agent-collectors" { nativeBuildInputs = [ pkgs.bash ]; }
      ''
        mkdir -p "$out/bin" "$out/libexec" "$out/default"
        # The shell resolves its translation catalogs through OMARCHY_PATH too.
        cp -r ${source}/default/i18n "$out/default/"
        for name in claude codex grok opencode copilot antigravity; do
          ln -s ${agentUsage}/bin/omarchy-agent-usage-"$name" "$out/bin/omarchy-agent-usage-$name"
        done
        install -m755 ${source}/bin/omarchy-agent-usage-update "$out/libexec/omarchy-agent-usage-update"
        install -m755 ${agentUpdate} "$out/bin/omarchy-agent-usage-update"
        patchShebangs "$out/libexec/omarchy-agent-usage-update"
      '';
  runtime =
    (with pkgs; [
      bash
      coreutils
      curl
      gawk
      gnused
      gnugrep
      networkmanager
      # The connection editor is available to the panel without installing
      # nm-applet in the profile's XDG autostart directories.
      networkmanagerapplet
      iproute2
      iw
      iputils
      jq
      wireplumber
      pulseaudio
      bluez
      util-linux
      fontconfig
      wl-clipboard
      blueman
      libnotify
      systemd
      which
      tailscale
      panelControls.helpers
      panelControls.bluetoothDevice
      browser
      laptopClosed
      tailscaleSend
      panelCalendarWeather.calendarSettings
      panelCalendarWeather.weatherSettings
      agentCollectors
      pkgs.findutils
      quickshell
    ])
    ++ panelControls.audioPackages;
  shell = pkgs.writeShellApplication {
    name = "hypr-controls-shell";
    runtimeInputs = runtime;
    text = ''
      # Keep the setuid pkexec ahead of any store copy a runtime input might add.
      export PATH="/run/wrappers/bin:$PATH"
      export HYPR_CONTROLS_THEME=${lib.escapeShellArg "${config.xdg.stateHome}/theme-menu/active"}
    ''
    + panelCalendarWeather.environment
    + ''
      export HYPR_AGENTS_SETTINGS=${
        lib.escapeShellArg (
          builtins.toJSON {
            providers = {
              claude.enabled = true;
              fireworks.enabled = false;
              codex.enabled = true;
              grok.enabled = true;
              opencode.enabled = true;
              copilot.enabled = true;
              antigravity.enabled = true;
            };
            refreshIntervalSec = 900;
            syncMode = "Off";
          }
        )
      }
      export OMARCHY_PATH=${agentCollectors}
    ''
    + panelControls.environment
    + ''
      export OMARCHY_MENU_FONT=${lib.escapeShellArg settings.appearance.monoFont}
      exec quickshell --no-color --path ${bundle}/shell
    '';
  };
  absent = pkgs.writeShellScriptBin "omarchy-cmd-present" ''
    exit 1
  '';
  menuSelect = pkgs.runCommand "omarchy-menu-select" { } ''
    mkdir -p "$out/bin"
    cp ${source}/bin/omarchy-menu-select "$out/bin/omarchy-menu-select"
    chmod u+w "$out/bin/omarchy-menu-select"
    patchShebangs "$out/bin/omarchy-menu-select"
  '';
  keybindingsScript = pkgs.runCommand "omarchy-menu-keybindings-script" { } ''
    install -Dm755 ${source}/bin/omarchy-menu-keybindings "$out/omarchy-menu-keybindings"
    substituteInPlace "$out/omarchy-menu-keybindings" \
      --replace-fail "printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \"SHIFT ALT\" \"L\" \"Copy URL from Web App\" \"sendshortcut\" \"SHIFT ALT,L,\"" 'return 0' \
      --replace-fail "printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \"SHIFT ALT\" \"D\" \"Download Video from Web App\" \"sendshortcut\" \"SHIFT ALT,D,\"" ':'
    patchShebangs "$out/omarchy-menu-keybindings"
  '';
  omarchyShell = pkgs.writeShellApplication {
    name = "omarchy-shell";
    runtimeInputs = [
      pkgs.quickshell
      pkgs.systemd
      pkgs.gnugrep
      pkgs.coreutils
    ];
    text = ''
      config=${lib.escapeShellArg "${bundle}/shell"}
      quiet=0
      if [[ ''${1:-} == -q ]]; then
        quiet=1
        shift
      fi
      fail() {
        if (( quiet )); then
          exit 0
        fi
        printf '%s\n' "''$1" >&2
        exit 1
      }
      if (( ''$# < 2 )); then
        fail "Usage: omarchy-shell <target> <method> [args...]"
      fi
      if [[ ''$1 == shell && ( ''$2 == summon || ''$2 == toggle ) && ''$# -eq 3 ]]; then
        set -- "''$1" "''$2" "''$3" "{}"
      fi
      ready() {
        quickshell ipc --path "''$config" show 2>/dev/null | grep -qx 'target shell'
      }
      systemctl --user start hyprland-panels.service
      for _ in {1..30}; do
        ready && break
        sleep 0.1
      done
      if ! ready; then
        systemctl --user restart hyprland-panels.service
        for _ in {1..30}; do
          ready && break
          sleep 0.1
        done
      fi
      ready || fail "omarchy-shell is not running"
      if ! output=$(quickshell ipc --path "''$config" call "''$@"); then
        fail "omarchy-shell is not running"
      fi
      case ''$output in
        "Target not found." | "Function not found." | "Too few arguments provided"* | "Too many arguments provided"* | unknown)
          fail "''$output"
          ;;
      esac
      if (( ! quiet )) && [[ -n ''$output ]]; then
        printf '%s\n' "''$output"
      fi
    '';
  };
  keybindings = pkgs.writeShellApplication {
    name = "omarchy-menu-keybindings";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.gawk
      pkgs.gnugrep
      pkgs.jq
      pkgs.perl
      pkgs.libxkbcommon
      pkgs.coreutils
      absent
      menuSelect
      omarchyShell
    ];
    text = ''
      exec ${keybindingsScript}/omarchy-menu-keybindings "''$@"
    '';
  };
  launcher = pkgs.writeShellApplication {
    name = "hypr-controls";
    runtimeInputs = [
      pkgs.quickshell
      pkgs.systemd
      pkgs.jq
      pkgs.gnugrep
      pkgs.coreutils
      pkgs.libnotify
      pkgs.procps
      agentCollectors
    ];
    text = ''
      export HYPR_CONTROLS_CONFIG=${bundle}/shell
      ${builtins.readFile (local + "/launch.sh")}
    '';
  };
in
{
  imports = [
    ./controls.nix
    ./calendar-weather.nix
    ./emojis.nix
    ./arxiv.nix
  ];

  config = {
    _module.args.panelShell = omarchyShell;
    home.packages = [
      launcher
      keybindings
      omarchyShell
      panelEmojis.open
      pkgs.quickshell
      pkgs.blueman
    ];
    systemd.user.services.hypr-agent-usage = {
      Unit.Description = "Refresh AI subscription usage for the bar";
      Service = {
        Type = "oneshot";
        ExecStart = "${agentCollectors}/bin/omarchy-agent-usage-update";
        UMask = "0077";
        TimeoutStartSec = 120;
      };
    };
    systemd.user.timers.hypr-agent-usage = {
      Unit.Description = "Refresh AI subscription usage every fifteen minutes";
      Timer = {
        OnStartupSec = "45s";
        OnUnitActiveSec = "15min";
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
    systemd.user.services.hyprland-panels = {
      Unit = {
        Description = "Themed control panels and authentication prompt";
        PartOf = [ "hyprland-session.target" ];
        After = [ "hyprland-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
        StartLimitIntervalSec = 30;
        StartLimitBurst = 3;
      };
      Service = {
        # The shell prompt must be the only authentication agent.
        ExecStartPre = [
          "-${pkgs.systemd}/bin/systemctl --user stop hyprpolkitagent.service"
        ];
        ExecStart = "${shell}/bin/hypr-controls-shell";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "hyprland-session.target" ];
    };
  };
}
