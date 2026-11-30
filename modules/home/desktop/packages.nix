{ pkgs, ... }:
{
  home.packages = with pkgs; [
    xdg-terminal-exec
    local.cliamp
    evince
    loupe
    nautilus
    sushi # Nautilus file previews
    (mpv.override { scripts = [ mpvScripts.mpris ]; })
    file-roller
    ghostty
    local.discord-themed
    libreoffice-qt-fresh
    pavucontrol
    qbittorrent
    local.telegram-themed
    wl-clipboard
    xclip
  ];
}
