{
  config,
  lib,
  pkgs,
  ...
}:
{
  services.pilot-reviews = {
    enable = true;
    piExecutable = "${pkgs.local.pi}/bin/pi";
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
