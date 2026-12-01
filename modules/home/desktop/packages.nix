{ pkgs, ... }:
{
  home.packages = with pkgs; [
    xdg-terminal-exec
    local.cliamp
    evince
    loupe
    nautilus
    (mpv.override { scripts = [ mpvScripts.mpris ]; })
    file-roller
    ghostty
    local.discord-themed
    pavucontrol
    qbittorrent
    local.telegram-themed
    wl-clipboard
    xclip
  ];
}
