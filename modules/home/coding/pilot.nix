{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  services.pilot = {
    enable = true;
    # The bundled SSH client must understand the fleet's host-key algorithms.
    package = inputs.pilot.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
      inherit (pkgs) openssh;
    };
    piExecutable = "${pkgs.local.pi}/bin/pi";
    environmentSettingsFile = lib.mkDefault null;
    sshAuthSock = "${config.home.homeDirectory}/.config/herdr/herdr.sock.agent";
    hubUrl = "http://terminus:7421";
    tokenFile = config.sops.secrets.PILOT_TOKEN.path;
    scout = {
      enable = true;
      intervalSec = 60;
      reposRoot = "${config.home.homeDirectory}/Repositories";
      endpoint = "http://relay.fritz.box:8081";
      model = "inkling-2-mini";
      reasoningEffort = "low";
      apiKeyFile = config.sops.secrets.LOCAL_LLM_RELAY_API_KEY.path;
    };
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
