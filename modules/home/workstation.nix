{ inputs, ... }:
{
  imports = [
    ./core
    ./desktop
    inputs.hex.homeManagerModules.hex
    inputs.pilot-reviews.homeManagerModules.default
    ./desktop/dictation.nix
    ./desktop/panels/local-ai.nix
    ./coding
    ./coding/pilot-reviews.nix
    ./work
    ./personal
    ./owner.nix
    ./owner/assistant-services.nix
    ./owner/coding.nix
    ./owner/desktop.nix
  ];
}
