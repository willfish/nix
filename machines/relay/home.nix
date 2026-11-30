{ pkgs, ... }:
{
  imports = [
    ../../modules/home/core
    ../../modules/home/coding/minimal.nix
    ../../modules/home/personal/email.nix
    ../../modules/home/personal/documents.nix
    ../../modules/home/personal/hermes.nix
    ../../modules/home/ai/inkling-mlx.nix
    ../../modules/home/ai/strata-rollback.nix
    ../../modules/home/owner.nix
    ../../modules/home/owner/assistant-services.nix
    ../../modules/home/owner/relay-readiness.nix
  ];
  machine.name = "relay";
  machine.localModelProvider = "relay";
  theme.default = "gruvbox";
  features.headlessBrowser = true;
  targets.darwin = {
    copyApps.enable = true;
    copyApps.directory = "Applications";
    linkApps.enable = false;
  };
  home.packages = with pkgs; [
    local.tailscale
    docker_29
    docker-compose
    pango
  ];
}
