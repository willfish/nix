{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  services.pilot-reviews = {
    enable = true;
    # The bundled SSH client must understand the fleet's host-key algorithms.
    package = inputs.pilot-reviews.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
      inherit (pkgs) openssh;
    };
    piExecutable = "${pkgs.local.pi}/bin/pi";
    piProviderExtensions = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      "${pkgs.local.pi-agy-acp}/index.ts"
    ];
    environmentSettingsFile = lib.mkDefault null;
    sshAuthSock = "${config.home.homeDirectory}/.config/herdr/herdr.sock.agent";
    # Enabled by default; the operator's saved off switch survives restart.
    autoStart = true;
    autoPublish = true;
    startPaused = false;
    initialReviewDispatch = true;
    notifications = true;
    concurrency = lib.mkDefault 1;
    tracked = true;
    menu = {
      enable = true;
      controllerHost = lib.mkDefault null;
      keybinding = "CTRL, H";
      browserCommand = [
        "${config.home.profileDirectory}/bin/brave"
        "--new-tab"
      ];
    };
  };
}
