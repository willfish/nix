{
  config,
  lib,
  ...
}:
{
  imports = [
    ./features.nix
    ./appearance.nix
    ./dotfiles.nix
    ../daily-workflow.nix
    ./environment.nix
    ./git.nix
    ./neovim.nix
    ./packages.nix
    ./shells.nix
  ];

  options.dotfiles.neovimInitFile = lib.mkOption {
    type = lib.types.path;
    default = ../../../home/config/nvim/init.lua;
    description = "Neovim init file included alongside Home Manager plugin configuration.";
  };

  options.dotfiles.sourceDirectory = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/.dotfiles";
    description = "Checkout used for runtime theme builds and home switches.";
  };

  config = {
    dconf.enable = lib.mkIf (!config.features.desktop) false;
    home.stateVersion = "26.05";
    home.enableNixpkgsReleaseCheck = false;
    programs.home-manager.enable = true;

    news.display = "silent";
    news.json = lib.mkForce { };
    news.entries = lib.mkForce [ ];
  };
}
