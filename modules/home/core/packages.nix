{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (pkgs) stdenv;
  inherit (config) features;
  muxWithDefaultBackend = pkgs.writeShellScriptBin "mux" ''
    export MUX_BACKEND="''${MUX_BACKEND:-${config.home.sessionVariables.MUX_BACKEND}}"
    exec ${pkgs.local.mux}/bin/mux "$@"
  '';
in
{
  home.packages =
    with pkgs;
    [
      # Shared shell, Git, Nix maintenance and diagnostics.
      openssl # Cryptographic library for SSL/TLS
      bat # Cat clone with syntax highlighting and git integration
      curl # Data transfer tool with support for many protocols
      delta # Git diff viewer with syntax highlighting
      duf # Disk usage utility with a user-friendly interface
      dust # Disk usage analyzer (alternative to du)
      fd # Fast, simple alternative to find
      findutils # GNU find, locate, xargs, etc.
      fzf # Fuzzy finder for command-line searches
      gawk # GNU awk
      gh # GitHub CLI for repository management
      git-ignore # Fetch .gitignore templates using the packaged gitignore.io client
      git-lfs # Large file support (filter configured in git.nix on all platforms)
      just # Project command runner used by the repository Justfile
      gnupg # OpenPGP encryption and signing tools
      jq # Command-line JSON processor
      local.read-sops-secret # Canonical reader for sops-nix secret files
      lsd # Modern ls alternative with icons
      lsof # Lists open files and their processes
      p7zip # 7-Zip file archiver (supports multiple formats)
      pwgen # Password generator
      ripgrep # Fast, recursive grep alternative
      age # File encryption tool used with sops-nix
      sops # Editor/encryption tool for SOPS-managed secrets
      ssh-to-age # Convert SSH Ed25519 keys to age recipients/identities
      tree # Displays directory tree structure
      unzip # Tool to extract ZIP archives
      yq-go # Native YAML processor
      zip # Tool to create ZIP archives

      nh
      nix-tree
      prek # Native pre-commit hook runner
      local.herdr
      muxWithDefaultBackend
      dig
      doggo
      inetutils
      nmap
      mtr
      htop
      fastfetch
    ]
    ++ lib.optionals features.work [
      valkey
      postgresql
      awscli2
      ssm-session-manager-plugin
      terraform
      terraform-docs
      terragrunt
      tflint
    ]
    ++ lib.optionals features.desktop [ xdg-terminal-exec ]
    ++ lib.optionals features.email [ himalaya ]
    ++ lib.optionals (features.accounting || features.work || features.personal) [
      oath-toolkit
      local.totp-from-sops
      local.totp-sops-import
    ]
    ++ lib.optionals features.documents [
      # Document tools for workstation and accounting automation.
      (texlive.combine {
        inherit (texlive)
          scheme-small
          enumitem
          titlesec
          fancyhdr
          parskip
          booktabs
          tools
          collection-fontsrecommended
          hyperref
          xcolor
          ;
      }) # LaTeX distribution for PDF generation
      pandoc # Universal markup converter

    ]
    ++ lib.optionals features.development [
      openssl.dev
      pkg-config
      dive
      lazydocker
      # Project-specific dependencies should live in project dev shells.
      bootdev-cli # Boot.dev lesson/challenge CLI
      gcc # GNU Compiler Collection
      go # Go compiler and tooling
      gnumake # GNU Make build automation tool
      makeWrapper # Nix utility to wrap executables with env vars
      rumdl # Native Markdown linter
      ruby
    ]
    ++ lib.optionals features.personal [
      # Audio tools
      ffmpeg # Audio/video conversion and inspection tools
      sox # Sound processing tool

    ]
    ++ lib.optionals (features.personal && !(stdenv.isLinux && features.desktop)) [ mpv ]
    ++ lib.optionals stdenv.isLinux [
      local.memscope
      netcat-openbsd # Darwin supplies /usr/bin/nc; its Nix package is broken.
      bandwhich # Terminal bandwidth utilization tool
      iftop # Real-time network bandwidth monitoring tool
      inxi # System information script
      isd # Interactive systemd journal browser
      nload # Network traffic and bandwidth monitor
      strace # System call tracer for debugging
      tshark # Network protocol analyzer (terminal version of Wireshark)
    ]
    ++ lib.optionals (stdenv.isLinux && features.desktop) [
      local.cliamp # Terminal music player
      evince # Omarchy's PDF reader
      loupe # Omarchy's image viewer; the MIME defaults point image/* at org.gnome.Loupe.desktop
      nautilus # Omarchy's file manager; GVfs is provided by the desktop service
      sushi # Nautilus file previews
      (mpv.override { scripts = [ mpvScripts.mpris ]; })
      file-roller # Graphical archive manager for opening and extracting archives
      ghostty # GPU-accelerated terminal emulator (system package on NixOS; set as default via TERMINAL + xdg-terminal-exec)
      local.discord-themed # Follow the active desktop palette
      libreoffice-qt-fresh # Office suite with Qt interface (docs, spreadsheets, etc.)
      pavucontrol # Graphical PulseAudio volume control
      qbittorrent # BitTorrent client with a user-friendly interface
      local.telegram-themed # Follow the active desktop palette
      wl-clipboard # Wayland clipboard tools for Hyprland, Hex and Neovim
      xclip # Clipboard tool (macOS has native pbcopy/pbpaste)
    ]
    ++ lib.optionals (features.work && features.desktop) [
      local.slack-themed
    ];
}
