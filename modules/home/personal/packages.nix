{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages =
    with pkgs;
    [
      ffmpeg
      sox
    ]
    # The desktop package list supplies mpv with MPRIS.
    ++ lib.optional (!config.features.desktop) mpv;
}
