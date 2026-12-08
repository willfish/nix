{
  description = "NixOS and Home Manager for Andromeda, Foundation and Terminus; nix-darwin and Home Manager for Relay.";

  inputs = {
    # System, Home Manager and development tooling.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Owner configuration and private integrations.
    nix-config.url = "git+ssh://git@github.com/willfish/nix-config.git";
    agent-bus = {
      url = "git+ssh://git@github.com/willfish/pi-switchboard.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep the independently tested runtimes in these flakes.
    pilot-reviews.url = "git+ssh://git@github.com/willfish/pilot-reviews?ref=main";
    tor-mcp.url = "git+ssh://git@github.com/willfish/tor-mcp?ref=master";
    outlook-mcp = {
      url = "git+ssh://git@github.com/willfish/outlook-mcp?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    newrelic-mcp = {
      url = "git+ssh://git@github.com/willfish/newrelic-mcp-c?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Agent, MCP and desktop flakes.
    llm-agents.url = "github:numtide/llm-agents.nix";
    hermes-agent.url = "github:NousResearch/hermes-agent/v0.23.6";
    # Official release binary; keep store paths compatible with herdr.cachix.org.
    herdr.url = "github:herdrdev/herdr-nix";
    hex = {
      url = "github:anomalyco/hex/v3.7.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    mux = {
      url = "github:willfish/mux";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    arxiv-mcp = {
      url = "github:willfish/arxiv-mcp";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    himalaya-mcp = {
      url = "github:willfish/himalaya-mcp";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    trade-tariff-tools = {
      url = "github:trade-tariff/trade-tariff-tools";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.pre-commit-hooks.follows = "pre-commit-hooks";
    };

    # Upstream sources and data; revisions and hashes are in flake.lock.
    agent-browser-source = {
      url = "github:vercel-labs/agent-browser/v0.45.0";
      flake = false;
    };
    arxiv-scanner-source = {
      url = "github:linuskelsey/arxiv-scanner";
      flake = false;
    };
    # mcp-update resolves the release selector to an immutable URL in flake.lock.
    brave-search-release = {
      type = "file";
      url = "https://registry.npmjs.org/@brave/brave-search-mcp-server/latest";
      flake = false;
    };
    herdr-copy-mode-source = {
      url = "github:willfish/herdr-copy-mode";
      flake = false;
    };
    inference-optimisation-skill-source = {
      url = "github:sybil-solutions/inference-optimisation-skill";
      flake = false;
    };
    mcp-dap-source = {
      url = "github:go-delve/mcp-dap-server";
      flake = false;
    };
    # Newest commit that still builds with NixOS 26.05's Go 1.26; HEAD requires Go 1.27.
    mcp-remote-go-source = {
      url = "github:naotama2002/mcp-remote-go/983541e6584e8b055d97b1cb3806bdfebf51b518";
      flake = false;
    };
    omarchy = {
      url = "github:basecamp/omarchy";
      flake = false;
    };
    omarchy-backgrounds = {
      url = "github:omacom/omarchy-themes-backgrounds";
      flake = false;
    };
    omarchy-calendar-source = {
      url = "github:tmn73/omarchy-calendar";
      flake = false;
    };
    omarchy-emojis-source = {
      url = "github:Wessel-Boers/omarchy-better-emojis";
      flake = false;
    };
    omarchy-github-source = {
      url = "github:robzolkos/omarchy-github";
      flake = false;
    };
    # SDDM and Plymouth assets from before Omarchy switched to greetd.
    omarchy-greeter = {
      url = "github:basecamp/omarchy/f989b43e91ab16ce3675bd1ec5535e093e907ce0";
      flake = false;
    };
    omarchy-herdr-source = {
      url = "github:jankeesvw/omarchy-herdr";
      flake = false;
    };
    omarchy-local-ai = {
      url = "github:sybil-solutions/omarchy-local-ai";
      flake = false;
    };
    omarchy-notification-center-source = {
      url = "github:jankeesvw/omarchy-notification-center";
      flake = false;
    };
    omarchy-spotify-source = {
      url = "github:stappmus/Omarchy-Spotify";
      flake = false;
    };
    omarchy-weather-source = {
      url = "github:eduardodallecort/omarchy-weather-radar";
      flake = false;
    };
    omarchy-webcam-source = {
      url = "github:kristoferlund/omarchy-webcam";
      flake = false;
    };
    omastats-source = {
      url = "github:crmne/omastats";
      flake = false;
    };
    opencode-source = {
      url = "github:anomalyco/opencode";
      flake = false;
    };
    pi-source = {
      url = "github:earendil-works/pi/main";
      flake = false;
    };
    pi-mcp-adapter-source = {
      url = "github:nicobailon/pi-mcp-adapter";
      flake = false;
    };
    pi-prompt-history-source = {
      url = "github:vedang/pi-prompt-history";
      flake = false;
    };
    slack-mcp-source = {
      url = "github:korotovsky/slack-mcp-server";
      flake = false;
    };
    telegram-mcp-source = {
      url = "github:chigwell/telegram-mcp";
      flake = false;
    };
    ttfx-source = {
      url = "github:omacom/ttfx";
      flake = false;
    };
  };

  outputs =
    inputs:
    let
      overlay = import ./flake/overlay.nix inputs;
      mkPkgs =
        system:
        import inputs.nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [ overlay ];
        };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      imports = [
        (import ./flake/machines.nix { inherit inputs mkPkgs overlay; })
        ./flake/packages.nix
        ./flake/dev-shell.nix
      ];
      flake.overlays.default = overlay;
      perSystem = { system, ... }: { _module.args.pkgs = mkPkgs system; };
    };
}
