{ config, pkgs, ... }:
{
  programs.hyprland.enable = true;
  # Region capture uses the KMS helper. The wrapper is what makes that promptless.
  programs.gpu-screen-recorder.enable = true;
  # Virtual camera loopback for OBS background blur/replacement during recording.
  boot = {
    kernelModules = [ "v4l2loopback" ];
    extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
    extraModprobeConfig = ''
      options v4l2loopback devices=1 video_nr=10 card_label="OBS Virtual Camera" exclusive_caps=1
    '';
  };
  security.pam.services.hyprlock = { };

  xdg.portal = {
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.hyprland = {
      default = [
        "hyprland"
        "gtk"
      ];
      "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      "org.freedesktop.impl.portal.Settings" = [ "gtk" ];
    };
  };
}
