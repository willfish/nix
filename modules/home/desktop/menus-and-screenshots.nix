{
  config,
  lib,
  pkgs,
  hyprTheme,
  hyprLockScreen,
  hyprNotifications,
  hyprCameraBg,
  ...
}:
let
  settings = import ../../../home/config/hyprland/settings.nix;
  fuzzelConfig = pkgs.writeText "hyprland-fuzzel.ini" ''
    include=${hyprTheme.file "fuzzel.ini"}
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
      hyprTheme.seed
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
      hyprTheme.seed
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
      pkgs.wireplumber
      pkgs.wl-clipboard
      hyprCameraBg
      hyprNotifications.notificationSend
    ];
    text = builtins.readFile ../../../home/config/hyprland/record.sh;
  };
  session = pkgs.writeShellApplication {
    name = "hypr-session";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.fuzzel
      pkgs.gawk
      hyprLockScreen
      pkgs.libnotify
      pkgs.systemd
    ];
    text = ''
      export HYPR_SESSION_FUZZEL_CONFIG=${lib.escapeShellArg fuzzelConfig}
      export HYPR_SESSION_PROMPT=${lib.escapeShellArg settings.session.prompt}
      export HYPR_SESSION_CONFIRM_NO=${lib.escapeShellArg settings.session.confirmNo}
      export HYPR_SESSION_CONFIRM_YES=${lib.escapeShellArg settings.session.confirmYes}
      export HYPR_SESSION_MENU_FILE=${sessionMenuFile}
      export HYPR_SESSION_STOP_LOCAL_LLM=${if config.desktop.suspendStopsLocalAi then "1" else "0"}
      ${builtins.readFile ../../../home/config/hyprland/session.sh}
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
in
{
  options.desktop.suspendStopsLocalAi = lib.mkEnableOption "stopping local AI workloads on suspend";

  config = {
    _module.args.hyprMenuPrograms = { inherit presentations record; };

    home.packages = [
      launcher
      presentations
      pkgs.grimblast
      record
      session
      pkgs.fuzzel
      pkgs.grim
      pkgs.satty
      pkgs.slurp
      pkgs.wl-clipboard
    ];

    # Unqualified Fuzzel launches inherit the same style as explicit menus.
    xdg.configFile."fuzzel/fuzzel.ini".source = fuzzelConfig;
    xdg.configFile."fuzzel/hyprland.ini".source = fuzzelConfig;
    xdg.configFile."satty/config.toml".source = sattyConfig;
    home.activation.screenshotDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run install -d -m 0700 ${lib.escapeShellArg screenshotDirectory}
    '';
  };
}
