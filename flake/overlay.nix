inputs: final: _prev:
let
  pkgs = final;
  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) system isLinux;
  unstable = inputs.nixpkgs-unstable.legacyPackages.${system};
  fromProgram = path: import path { inherit pkgs; };
  scriptBody = path: lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile path);
in
{
  # NixOS and Home Manager modules also use these upstream package names.
  inherit (pkgs.local)
    brave
    ecs
    hermes-agent
    tailscale
    ;

  local = {
    brave = inputs.brave-nixpkgs.legacyPackages.${system}.brave;
    ecs = inputs.trade-tariff-tools.packages.${system}.ecs;
    inherit (unstable) cliamp mcp-nixos tailscale;
    arxiv-mcp = inputs.arxiv-mcp.packages.${system}.default;
    herdr = inputs.herdr.packages.${system}.default;
    himalaya-mcp = inputs.himalaya-mcp.packages.${system}.default;
    mux = inputs.mux.packages.${system}.default;
    newrelic-mcp = inputs.newrelic-mcp.packages.${system}.default;
    outlook-mcp = inputs.outlook-mcp.packages.${system}.default;

    pi = pkgs.callPackage ../packages/pi { source = inputs.pi-source; };
    opencode = pkgs.callPackage ../packages/opencode {
      source = inputs.opencode-source;
      inherit (unstable) bun;
    };
    claude-code = inputs.llm-agents.packages.${system}.claude-code.override {
      disableTelemetry = true;
    };
    hermes-agent = import ../packages/hermes {
      inherit system;
      hermesInput = inputs.hermes-agent;
    };

    brave-search-mcp-server = pkgs.callPackage ../packages/mcp/brave-search-mcp-server.nix {
      source = inputs.brave-search-release;
    };
    mcp-dap-server = pkgs.callPackage ../packages/mcp/mcp-dap-server.nix {
      source = inputs.mcp-dap-source;
    };
    mcp-remote-go = pkgs.callPackage ../packages/mcp/mcp-remote-go.nix { };
    pi-mcp-adapter = pkgs.callPackage ../packages/mcp/pi-mcp-adapter.nix {
      source = inputs.pi-mcp-adapter-source;
    };
    pi-prompt-history = pkgs.callPackage ../packages/pi/prompt-history.nix {
      source = inputs.pi-prompt-history-source;
    };
    slack-mcp-server = pkgs.callPackage ../packages/mcp/slack-mcp-server.nix {
      source = inputs.slack-mcp-source;
    };
    telegram-mcp = pkgs.callPackage ../packages/mcp/telegram-mcp.nix {
      source = inputs.telegram-mcp-source;
    };
    telegram-login = import ../programs/telegram-login {
      inherit pkgs;
      inherit (pkgs.local.telegram-mcp.passthru) interpreter;
    };

    activation-dbus = pkgs.symlinkJoin {
      name = "home-activation-dbus";
      paths = [
        pkgs.dbus
        pkgs.dconf
      ];
    };
    private-access-probe = pkgs.writeShellApplication {
      name = "probe-private-access";
      runtimeInputs = [
        pkgs.sops
        pkgs.ssh-to-age
      ];
      text = builtins.readFile ../scripts/probe-private-access;
    };
    agent-browser = import ../programs/agent-browser {
      inherit pkgs;
      source = inputs.agent-browser-source;
    };
    agent-usage = fromProgram ../programs/agent-usage;
    arxiv-status = fromProgram ../programs/arxiv-status;
    audiobook-library = fromProgram ../programs/audiobook-library;
    audit-skills = fromProgram ../programs/audit-skills;
    aws-access-portal = fromProgram ../programs/aws-access-portal;
    check-flake-lock-update = fromProgram ../programs/check-flake-lock-update;
    color-contrast = fromProgram ../programs/color-contrast;
    daily-agenda = fromProgram ../programs/daily-agenda;
    daily-launcher = fromProgram ../programs/daily-launcher;
    darwin-deployment = fromProgram ../programs/darwin-deployment;
    git-branches = fromProgram ../programs/git-branches;
    github-notification-watch = fromProgram ../programs/github-notification-watch;
    git-cleanup = pkgs.writeShellScriptBin "git-cleanup" (
      lib.replaceStrings
        [ "wtclean=wtclean" "prune_git=git" ]
        [ "wtclean=${pkgs.local.wtclean}/bin/wtclean" "prune_git=${pkgs.git}/bin/git" ]
        (scriptBody ../programs/git-cleanup/git-cleanup.sh)
    );
    hermes-config = fromProgram ../programs/hermes-config;
    import-omarchy-community = fromProgram ../programs/import-omarchy-community;
    launcher-projects = fromProgram ../programs/launcher-projects;
    mcp-update = fromProgram ../programs/mcp-update;
    nix-storage-report = fromProgram ../programs/nix-storage-report;
    opencode-adapt = fromProgram ../programs/opencode-adapt;
    pi-config = fromProgram ../programs/pi-config;
    pi-token-report = fromProgram ../programs/pi-token-report;
    prompt-capture-mitm = fromProgram ../programs/prompt-capture;
    read-sops-secret = pkgs.writeShellApplication {
      name = "read-sops-secret";
      bashOptions = [ ];
      runtimeInputs = [ pkgs.fzf ];
      text = scriptBody ../programs/secrets-helpers/read-sops-secret.sh;
    };
    repo-tools = fromProgram ../programs/collections/repo-tools;
    skill-tools = fromProgram ../programs/collections/skill-tools;
    slack-session = fromProgram ../programs/slack-session;
    standup-recap = fromProgram ../programs/standup-recap;
    theme-menu = fromProgram ../programs/theme-menu;
    totp-from-sops = pkgs.writeShellApplication {
      name = "totp-from-sops";
      bashOptions = [ ];
      runtimeInputs = [
        pkgs.oath-toolkit
        pkgs.coreutils
        pkgs.fzf
      ];
      text = scriptBody ../programs/secrets-helpers/totp-from-sops.sh;
    };
    totp-sops-import = pkgs.writeShellApplication {
      name = "totp-sops-import";
      bashOptions = [ ];
      runtimeInputs = [
        pkgs.oath-toolkit
        pkgs.sops
        pkgs.jq
        pkgs.coreutils
        pkgs.gnugrep
      ];
      text = scriptBody ../programs/secrets-helpers/totp-sops-import.sh;
    };
    upstream-status = fromProgram ../programs/upstream-status;
    wallpaper-cycle = fromProgram ../programs/wallpaper-cycle;
    wtclean = fromProgram ../programs/wtclean;
    youtube-extract = fromProgram ../programs/youtube-extract;
  }
  // lib.optionalAttrs isLinux {
    arxiv-library = inputs.arxiv-mcp.packages.${system}.maintenance;
    antigravity-cli = pkgs.callPackage ../packages/antigravity-cli { };
    ttfx = pkgs.callPackage ../packages/ttfx { source = inputs.ttfx-source; };
    tor-mcp = inputs.tor-mcp.packages.${system}.default;
    # Hex's parser needs Rust >=1.97. Keep runtime libraries on the host pin.
    hex-voice = inputs.hex.packages.${system}.default.override {
      rustPlatform = pkgs.makeRustPlatform { inherit (unstable) cargo rustc; };
    };

    audio-controls = fromProgram ../programs/audio-controls;
    book-library = fromProgram ../programs/book-library;
    discord-themed = fromProgram ../programs/discord-themed;
    herdr-app = pkgs.callPackage ../programs/herdr-app { };
    herdr-notification-focus = fromProgram ../programs/herdr-notification-focus;
    herdr-sleep-inhibit = fromProgram ../programs/herdr-sleep-inhibit;
    login-theme-apply = fromProgram ../programs/login-theme-apply;
    memscope = pkgs.callPackage ../programs/memscope { };
    newrelic-brief = fromProgram ../programs/newrelic-brief;
    nm-auto-secret-agent = fromProgram ../programs/nm-auto-secret-agent;
    omapager-tools = lib.makeOverridable (import ../programs/omapager-tools) { inherit pkgs; };
    panel-settings = fromProgram ../programs/panel-settings;
    slack-themed = fromProgram ../programs/slack-themed;
    telegram-theme = fromProgram ../programs/telegram-theme;
    telegram-themed = fromProgram ../programs/telegram-themed;
  };
}
