{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.agent-bus.homeManagerModules.default
    ./opencode.nix
    ./pi.nix
  ];

  programs.pi-agent-bus = {
    enable = lib.mkDefault true;
    package = lib.mkDefault (
      pkgs.applyPatches {
        name = "pi-switchboard-herdr-app";
        src = inputs.agent-bus.packages.${pkgs.stdenv.hostPlatform.system}.pi-extension;
        patches = [ ../../../packages/pi/agent-bus-herdr-app.patch ];
      }
    );
  };
}
