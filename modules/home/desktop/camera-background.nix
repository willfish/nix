{
  config,
  lib,
  pkgs,
  hyprTheme,
  ...
}:
let
  backgroundsDir = "${config.home.homeDirectory}/Pictures/CameraBackgrounds";
  cameraBackground = pkgs.writeShellApplication {
    name = "hypr-camera-bg";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.fuzzel
      pkgs.gawk
      pkgs.gnugrep
      pkgs.jq
      pkgs.libnotify
      pkgs.nautilus
      pkgs.procps
      pkgs.v4l-utils
      config.programs.obs-studio.finalPackage
      hyprTheme.seed
    ];
    text = ''
      export HYPR_CAMERA_BG_DIR=${lib.escapeShellArg backgroundsDir}
      export HYPR_CAMERA_BG_FUZZEL_CONFIG=${lib.escapeShellArg "${config.xdg.configHome}/fuzzel/fuzzel.ini"}
      ${builtins.readFile ../../../home/config/hyprland/camera-background.sh}
    '';
  };
in
{
  programs.obs-studio = {
    enable = true;
    plugins = [ pkgs.obs-studio-plugins.obs-backgroundremoval ];
  };

  _module.args.hyprCameraBg = cameraBackground;

  home.packages = [ cameraBackground ];

  home.activation.cameraBackgroundsDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run install -d -m 0755 ${lib.escapeShellArg backgroundsDir}
  '';
}
