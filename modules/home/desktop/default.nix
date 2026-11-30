{ lib, ... }:
{
  imports = [
    ./daily-workflow.nix
    ./desktop-files.nix
    ./hyprland.nix
    ./hyprland-panels.nix
    ./launcher.nix
    ./network.nix
    ./omapager.nix
    ./omarchy-spotify.nix
  ];

  options.desktop = {
    locker = lib.mkOption {
      type = lib.types.enum [
        "hyprlock"
        "swaylock"
      ];
      default = "hyprlock";
      description = "Screen locker for the Hyprland session.";
    };
    allAudioDevices = lib.mkEnableOption "audio controls for all devices";
    suspendStopsLocalAi = lib.mkEnableOption "stopping local AI workloads on suspend";
    dockDisplays = lib.mkEnableOption "disabling the built-in display while an external display is connected";
    dictation.cpuOnly = lib.mkEnableOption "CPU transcription and software rendering for Hex";
    localAi = {
      enable = lib.mkEnableOption "the Omarchy local AI panel";
      sharedGpu = lib.mkEnableOption "the shared NVIDIA GPU recipe and its API key configuration";
    };
    gimpMimeDefaults = lib.mkEnableOption "GIMP as the default handler for additional image formats";
    replaceManagedFiles = lib.mkEnableOption "replacing existing desktop files managed by Home Manager";
    managedNetwork = lib.mkEnableOption "NetworkManager Wi-Fi secret agent and automatic reconnect";
    switchboardMenu = lib.mkEnableOption "the Switchboard desktop entry";
  };

  config.features = {
    desktop = true;
    visibleBrowser = true;
  };
}
