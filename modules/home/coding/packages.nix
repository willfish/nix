{ pkgs, ... }:
{
  # Project-specific dependencies (gcc, go, ruby, make, etc.) belong in project dev shells.
  home.packages = with pkgs; [
    openssl.dev
    pkg-config
    dive
    lazydocker
    bootdev-cli
    makeWrapper
    rumdl
  ];
}
