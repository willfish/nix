{ lib, ... }:
{
  imports = [
    ./desktop-files.nix
    ./hyprland.nix
    ./bar.nix
    ./lock-and-idle.nix
    ./wallpaper.nix
    ./menus-and-screenshots.nix
    ./camera-background.nix
    ./browser.nix
    ./packages.nix
    ./panels
    ./launcher.nix
    ./network.nix
    ./panels/notifications.nix
    ./panels/media.nix
  ];

  options.desktop = {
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
