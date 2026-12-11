{ pkgs, ... }:
{
  imports = [ ../../modules/home/workstation.nix ];

  machine.name = "foundation";
  theme.default = "tokyo-night";
  desktop.dockDisplays = true;
  desktop.localAi.enable = true;
  services.pilot.menu.controllerHost = "andromeda";
  home.packages = [ pkgs.local.herdr-app ];
}
