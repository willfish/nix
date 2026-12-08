{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  herdrSrc = upstreamSources.omarchyHerdr;
  omastatsSrc = upstreamSources.omastats;
  webcamSrc = upstreamSources.omarchyWebcam;
  githubSrc = upstreamSources.omarchyGithub;

  # Immutable helper directory for omastats-sampler so it never trusts user PATH
  # while still finding pciutils, iproute2, iw, curl, and NixOS nvidia-smi.
  omastatsTools = pkgs.symlinkJoin {
    name = "omastats-tools";
    paths = [
      pkgs.pciutils
      pkgs.iproute2
      pkgs.iw
      pkgs.curl
    ];
  };

  omastatsSampler = pkgs.rustPlatform.buildRustPackage {
    pname = "omastats-sampler";
    version = "1.9.2";
    src = "${omastatsSrc}/sampler";
    cargoLock.lockFile = "${omastatsSrc}/sampler/Cargo.lock";
    postPatch = ''
      substituteInPlace src/util.rs \
        --replace-fail 'const TOOL_DIRS: [&str; 2] = ["/usr/bin", "/bin"];' \
          'const TOOL_DIRS: [&str; 5] = ["${omastatsTools}/bin", "/run/current-system/sw/bin", "/run/opengl-driver/bin", "/usr/bin", "/bin"];'
    '';
    doCheck = false;
  };

  herdrSessions = pkgs.runCommand "omarchy-herdr-sessions" { } ''
    mkdir -p "$out/bin"
    install -m755 ${herdrSrc}/bin/herdr-sessions "$out/bin/herdr-sessions"
    substituteInPlace "$out/bin/herdr-sessions" \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch "hl.dsp.focus({ workspace = '$aws' })" >/dev/null 2>&1''} \
        'hyprctl dispatch workspace "$aws" >/dev/null 2>&1' \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch "hl.dsp.focus({ window = 'address:$aaddr' })" >/dev/null 2>&1''} \
        'hyprctl dispatch focuswindow "address:$aaddr" >/dev/null 2>&1' \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch "hl.dsp.focus({ workspace = '$workspace' })" >/dev/null 2>&1''} \
        'hyprctl dispatch workspace "$workspace" >/dev/null 2>&1' \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch "hl.dsp.focus({ window = 'address:$address' })" >/dev/null 2>&1''} \
        'hyprctl dispatch focuswindow "address:$address" >/dev/null 2>&1' \
      --replace-fail ${lib.escapeShellArg ''hyprctl dispatch "hl.dsp.focus({ workspace = '$name' })" >/dev/null 2>&1''} \
        'hyprctl dispatch workspace "$name" >/dev/null 2>&1' \
      --replace-fail 'if command -v foot >/dev/null 2>&1;' \
        'if command -v ghostty >/dev/null 2>&1; then launch_detached ghostty "--class=$APP_ID" "--working-directory=$HOME" -e "''${herdr_cmd[@]}"; elif command -v foot >/dev/null 2>&1;'
    patchShebangs "$out/bin/herdr-sessions"
  '';

  herdrStatus = pkgs.writeShellApplication {
    name = "hypr-herdr-status";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.hyprland
      pkgs.local.herdr
      herdrSessions
    ];
    text = ''
      export PATH="$HOME/.local/bin:$PATH"
      raw=$(timeout 4 ${herdrSessions}/bin/herdr-sessions list 2>/dev/null || true)
      if [[ -z $raw ]]; then
        jq -nc '{text:"", tooltip:"Herdr", class:"idle"}'
        exit 0
      fi
      jq -nc --argjson data "$raw" '
        ($data.sessions // [] | map(select(.running == true))) as $running
        | ($running | length) as $count
        | ([$running[] | (.agents // [])[] | .state]) as $states
        | (if any($states[]; . == "blocked") then "blocked"
           elif any($states[]; . == "done" or . == "finished") then "done"
           elif any($states[]; . == "working" or . == "running") then "working"
           else "idle" end) as $cls
        | if $count == 0 then
            {text:"", tooltip:"No running Herdr sessions", class:"idle"}
          else
            {
              text: ("󰚩 " + ($count | tostring)),
              tooltip: (($count | tostring) + " running Herdr session" + (if $count == 1 then "" else "s" end) + " (" + $cls + ")"),
              class: $cls
            }
          end
      ' 2>/dev/null || jq -nc '{text:"", tooltip:"Herdr", class:"idle"}'
    '';
  };

  launchWebapp = pkgs.writeShellApplication {
    name = "omarchy-launch-webapp";
    runtimeInputs = [
      pkgs.local.brave
      pkgs.xdg-utils
    ];
    text = ''
      url=''${1:-}
      [[ -n $url ]] || exit 2
      if command -v brave >/dev/null 2>&1; then
        exec brave --app="$url"
      fi
      exec xdg-open "$url"
    '';
  };

  install = ''
    mkdir -p "$out/shell/plugins/herdr" \
             "$out/shell/plugins/omastats" \
             "$out/shell/plugins/webcam" \
             "$out/shell/plugins/github"

    # Herdr panel (jankeesvw.herdr).
    cp -a ${herdrSrc}/. "$out/shell/plugins/herdr/"
    chmod -R u+w "$out/shell/plugins/herdr"
    rm -rf "$out/shell/plugins/herdr/.git" "$out/shell/plugins/herdr/preview.png"
    cp ${herdrSessions}/bin/herdr-sessions "$out/shell/plugins/herdr/bin/herdr-sessions"
    printf '%s\n' 'module HerdrPanel' 'Panel 1.0 Panel.qml' 'Card 1.0 Card.qml' > "$out/shell/plugins/herdr/qmldir"

    # OmaStats system monitor (crmne.omastats) backed by our compiled Rust sampler.
    cp -a ${omastatsSrc}/. "$out/shell/plugins/omastats/"
    chmod -R u+w "$out/shell/plugins/omastats"
    rm -rf "$out/shell/plugins/omastats/.git" \
           "$out/shell/plugins/omastats/bin" \
           "$out/shell/plugins/omastats/sampler" \
           "$out/shell/plugins/omastats/preview"*.png
    substituteInPlace "$out/shell/plugins/omastats/OmaStatsService.qml" \
      --replace-fail 'command: ["/usr/bin/python3", "-I", root.samplerPath, "--interval", "1"]' \
        'command: ["${omastatsSampler}/bin/omastats-sampler", "--interval", "1"]'
    printf '%s\n' 'module OmaStats' 'OmaStatsService 1.0 OmaStatsService.qml' 'OmaStatsWidget 1.0 OmaStatsWidget.qml' > "$out/shell/plugins/omastats/qmldir"

    # Webcam V4L2 controls (io.github.kristoferlund.webcam).
    cp -a ${webcamSrc}/. "$out/shell/plugins/webcam/"
    chmod -R u+w "$out/shell/plugins/webcam"
    rm -rf "$out/shell/plugins/webcam/.git" "$out/shell/plugins/webcam/tests" "$out/shell/plugins/webcam/preview.png"
    patchShebangs "$out/shell/plugins/webcam/webcamctl"
    printf '%s\n' 'module WebcamControls' 'Panel 1.0 Panel.qml' 'BarWidget 1.0 BarWidget.qml' > "$out/shell/plugins/webcam/qmldir"

    # GitHub dashboard (robzolkos.github).
    cp -a ${githubSrc}/. "$out/shell/plugins/github/"
    chmod -R u+w "$out/shell/plugins/github"
    rm -rf "$out/shell/plugins/github/.git" "$out/shell/plugins/github/tests" "$out/shell/plugins/github/preview.png"
    patchShebangs "$out/shell/plugins/github/omarchy-github-fetch"
    printf '%s\n' 'module GithubPanel' 'Panel 1.0 Panel.qml' 'Service 1.0 Service.qml' 'UrlLauncher 1.0 UrlLauncher.qml' > "$out/shell/plugins/github/qmldir"
  '';

  runtimeInputs = [
    pkgs.gh
    pkgs.ghostty
    pkgs.local.herdr
    pkgs.v4l-utils
    herdrSessions
    launchWebapp
    omastatsSampler
  ];

  environment = ''
    export PATH="$HOME/.local/bin:$PATH"
    export QML2_IMPORT_PATH="${pkgs.qt6.qtmultimedia}/lib/qt-6/qml''${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
    export QT_PLUGIN_PATH="${pkgs.qt6.qtmultimedia}/lib/qt-6/plugins''${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
    export HYPR_HERDR_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/herdr-settings.json"}
    export HYPR_OMASTATS_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/omastats-settings.json"}
    export HYPR_WEBCAM_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/webcam-settings.json"}
    export HYPR_GITHUB_SETTINGS=${lib.escapeShellArg "${config.xdg.configHome}/hyprland/github-settings.json"}
  '';
in
{
  config = {
    _module.args.panelCommunity = {
      inherit
        install
        runtimeInputs
        environment
        herdrStatus
        omastatsSampler
        ;
    };

    home.packages = [
      herdrStatus
      pkgs.v4l-utils
    ];
  };
}
