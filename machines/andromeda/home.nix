{
  config,
  pkgs,
  ...
}:
{
  imports = [ ../../modules/home/workstation.nix ];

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
  services.pilot = {
    concurrency = 2;
    environmentSettingsFile = "${config.home.homeDirectory}/.config/pilot/automatic-environments.json";
  };
  home.packages = [
    pkgs.gimp
    pkgs.libation
  ];
}
