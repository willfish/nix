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
    # The same secret tooling supports accounting, work and personal automation.
    ++ lib.optionals (features.accounting || features.work || features.personal) [
      oath-toolkit
      local.totp-from-sops
      local.totp-sops-import
    ]
    ++ lib.optionals stdenv.isLinux [
      local.memscope
      netcat-openbsd # Darwin supplies /usr/bin/nc; its Nix package is broken.
      inxi # System information script
      isd # Interactive systemd journal browser
      nload # Network traffic and bandwidth monitor
      strace # System call tracer for debugging
    ]
    ++ lib.optionals (stdenv.isLinux && features.networkCapture) [
      bandwhich # Terminal bandwidth utilization tool
      iftop # Real-time network bandwidth monitoring tool
      tshark # Network protocol analyzer (terminal version of Wireshark)
    ];
}
