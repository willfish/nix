{
  config,
  inputs,
  pkgs,
  ...
}:
{
  imports = [
    ../../modules/home/core
    ../../modules/home/desktop
    inputs.hex.homeManagerModules.hex
    inputs.pilot-reviews.homeManagerModules.default
    ../../modules/home/desktop/dictation.nix
    ../../modules/home/desktop/omarchy-local-ai.nix
    ../../modules/home/coding
    ../../modules/home/coding/pilot-reviews.nix
    ../../modules/home/work
    ../../modules/home/personal
    ../../modules/home/owner.nix
    ../../modules/home/owner/assistant-services.nix
    ../../modules/home/owner/desktop.nix
  ];
  machine.name = "andromeda";
  machine.localModelProvider = "andromeda";
  theme.default = "rose-pine";
  desktop = {
    locker = "swaylock";
    allAudioDevices = true;
    suspendStopsLocalAi = true;
    dictation.cpuOnly = true;
    gimpMimeDefaults = true;
    localAi = {
      enable = true;
      sharedGpu = true;
    };
  };
  services.pilot-reviews = {
    concurrency = 5;
    environmentSettingsFile = "${config.home.homeDirectory}/.config/pilot-reviews/automatic-environments.json";
  };
  home.packages = [
    pkgs.gimp
    pkgs.libation
  ];
}
