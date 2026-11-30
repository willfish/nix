{ pkgs, ... }:
{
  # Project-specific dependencies belong in project dev shells.
  home.packages = with pkgs; [
    openssl.dev
    pkg-config
    dive
    lazydocker
    bootdev-cli
    gcc
    go
    gnumake
    makeWrapper
    rumdl
    ruby
  ];
}
