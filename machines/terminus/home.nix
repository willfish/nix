{ pkgs, ... }:
{
  imports = [
    ../../modules/home/core
    ../../modules/home/coding/minimal.nix
    ../../modules/home/nas
    ../../modules/home/owner.nix
  ];
  machine.name = "terminus";
  features.networkCapture = false;
  theme.default = "catppuccin";
  nas.arxiv.mode = "server";
  nas.books.mode = "server";
  home.packages = [ pkgs.immich-go ];
}
