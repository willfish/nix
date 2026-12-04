{
  config,
  lib,
  pkgs,
  ...
}:
let
  settings = import ../../../../home/config/hyprland/settings.nix;
  source = import ../themes/omarchy-source.nix;
  local = ../../../../home/config/hyprland/controls;
  install = ''
    for panel in audio bluetooth network tailscale; do
      cp -r ${source}/shell/plugins/panels/"$panel" "$out/shell/plugins/panels/"
    done
  '';
  patchAudio = ''
    patch --batch -d "$out" -p1 < ${local}/all-audio-devices.patch
  '';
  patchTailscale = ''
    # pkexec realpath()s its program. The packaged tailscale path is a symlink to
    # tailscaled, so the command starts the daemon and exits before setting an operator.
    substituteInPlace "$out/shell/plugins/panels/tailscale/Service.qml" \
      --replace-fail '["pkexec", "tailscale", "set", "--operator=" + userName]' \
      '["/run/wrappers/bin/pkexec", "${tailscaleCli}", "set", "--operator=" + userName]'
  '';
  # Only these reviewed helpers enter the panel process's PATH, not Omarchy's
  # installer, updater, session launcher or plugin loader.
  helpers = pkgs.runCommand "omarchy-panel-helpers" { } ''
    mkdir -p "$out/bin"
    for name in audio-output-set-default audio-input-set-default audio-output-sink \
      audio-sink-availability network-status network-band cmd-present bluetooth-power; do
      cp ${source}/bin/omarchy-"$name" "$out/bin/"
    done
    chmod -R u+w "$out"
    substituteInPlace "$out/bin/omarchy-audio-sink-availability" \
      --replace-fail 'fronted="$(omarchy-audio-tuning fronted-sink 2>/dev/null || true)"' 'fronted=""'
    patchShebangs "$out/bin"
  '';
  # A real file, not the packaged symlink. Forces CLI argv0 after pkexec's shebang reset.
  tailscaleCli = pkgs.writeShellScript "tailscale-cli" ''
    exec -a tailscale ${pkgs.local.tailscale}/bin/.tailscaled-wrapped "$@"
  '';
  bluetooth = pkgs.writeShellApplication {
    name = "omarchy-bluetooth";
    runtimeInputs = [
      helpers
      pkgs.bluez
      pkgs.coreutils
      pkgs.gawk
      pkgs.util-linux
      pkgs.blueman
    ];
    text = ''
      action=''${1:-}
      shift || true
      if [[ ''${1:-} == -- ]]; then
        shift
      fi
      case "$action" in
        on|off|toggle)
          exec omarchy-bluetooth-power "$action"
          ;;
        connect|disconnect|forget|pair)
          address=''${1:-}
          [[ $address =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]] || exit 2
          case "$action" in
            connect|disconnect) exec timeout 20 bluetoothctl "$action" "$address" ;;
            forget)
              timeout 10 bluetoothctl disconnect "$address" >/dev/null 2>&1 || true
              exec timeout 20 bluetoothctl remove "$address"
              ;;
            pair) exec blueman-manager ;;
          esac
          ;;
        *) exit 2 ;;
      esac
    '';
  };
  audioPackages = lib.optional config.desktop.allAudioDevices pkgs.local.audio-controls;
  environment = ''
    export HYPR_CONTROLS_SETTINGS=${
      lib.escapeShellArg (
        builtins.toJSON {
          inherit (settings.bar) position width;
          inherit (config.desktop) allAudioDevices;
          font = settings.appearance.monoFont;
        }
      )
    }
  '';
in
{
  options.desktop.allAudioDevices = lib.mkEnableOption "audio controls for all devices";

  config = {
    _module.args.panelControls = {
      inherit
        install
        patchAudio
        patchTailscale
        helpers
        bluetooth
        audioPackages
        environment
        ;
    };
    # Start its pairing agent on demand via D-Bus, not a second login applet.
    xdg.configFile."autostart/blueman.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Blueman Applet
      Hidden=true
    '';
    # Authentication prompts remain visible even when notifications are muted.
    dconf.settings."org/blueman/general".notification-daemon = false;
  };
}
