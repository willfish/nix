{ lib, pkgs, ... }:
{
  imports = [
    ./.
    ../coding/minimal.nix
    ../coding/packages.nix
    ../personal/documents.nix
  ];
  features = {
    development = true;
    headlessBrowser = true;
    visibleBrowser = true;
    willVoice = lib.mkIf pkgs.stdenv.isDarwin true;
  };
  home = lib.mkIf pkgs.stdenv.isDarwin {
    sessionVariables.MUX_BACKEND = lib.mkForce "herdr-app";
    packages = with pkgs; [
      local.tailscale
      xdg-terminal-exec
    ];
  };
  targets = lib.mkIf pkgs.stdenv.isDarwin {
    darwin = {
      copyApps.enable = true;
      copyApps.directory = "Applications";
      linkApps.enable = false;
    };
  };
}
