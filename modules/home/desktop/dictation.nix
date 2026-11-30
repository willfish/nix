{
  config,
  pkgs,
  lib,
  ...
}:
{
  programs.hex = {
    enable = true;
    package = pkgs.local.hex-voice;
    autostart = true;
    installModel = true;
    language = "en";
    settings = {
      shortcut_mode = "toggle";
      paste_with_shift = true;
    };
  };
  # Leave VRAM for local models: CPU transcription and Lavapipe UI rendering.
  systemd.user.services.hex = lib.mkIf config.desktop.dictation.cpuOnly {
    Service.Environment = [
      "TRANSCRIBE_BACKENDS=cpu"
      "VK_DRIVER_FILES=${pkgs.mesa}/share/vulkan/icd.d/lvp_icd.x86_64.json"
    ];
  };
  # The running portal may retain the application dirs from before a profile
  # switch. Publish its app ID in the stable user directory as well.
  xdg.dataFile."applications/anomaly.hex.desktop" = {
    source = "${config.programs.hex.package}/share/applications/anomaly.hex.desktop";
  };
}
