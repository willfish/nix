{ inputs, pkgs, ... }:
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
  machine.name = "foundation";
  theme.default = "tokyo-night";
  desktop.dockDisplays = true;
  desktop.localAi.enable = true;
  services.pilot-reviews.menu.controllerHost = "andromeda";
  home.packages = [ pkgs.local.herdr-app ];
}
