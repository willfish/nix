{
  config,
  lib,
  pkgs,
  ...
}:

# Expose the capture helper on PATH when opt-in prompt capture is enabled.
let
  promptCapture = import ./prompt-capture.nix { inherit pkgs; };
in
{
  home.file.".local/bin/prompt-capture" = lib.mkIf config.features.promptCapture {
    source = "${promptCapture}/bin/prompt-capture";
  };
}
