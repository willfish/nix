{ pkgs, ... }:
{
  imports = [
    ../../modules/home/core
    ../../modules/home/coding/harness.nix
    ../../modules/home/coding/mcp.nix
    ../../modules/home/personal/email.nix
    ../../modules/home/personal/hermes.nix
    ../../modules/home/ai/inkling-mlx.nix
    ../../modules/home/owner.nix
    ../../modules/home/owner/assistant-services.nix
    ../../modules/home/macos-server-home.nix
  ];
  machine.name = "relay";
  machine.localModelProvider = "relay";
  theme.default = "gruvbox";
  features.headlessBrowser = true;
  targets.darwin = {
    copyApps.enable = false;
    linkApps.enable = false;
  };
  home.packages = with pkgs; [
    local.tailscale
    pango
  ];
}
