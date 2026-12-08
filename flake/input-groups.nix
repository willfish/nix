{ inputs, lib }:
let
  groups = {
    # Core OS, Home Manager, Darwin and Nix repository tooling.
    system = [
      "flake-parts"
      "home-manager"
      "nix-darwin"
      "nix-index-database"
      "nixos-hardware"
      "nixpkgs"
      "nixpkgs-unstable"
      "pre-commit-hooks"
      "sops-nix"
      "treefmt-nix"
    ];

    # Self-contained flakes and unpatched upstream sources or data assets.
    # brave-search-release is managed by mcp-update rather than raw nix flake update.
    flakes = [
      "arxiv-mcp"
      "brave-search-release"
      "herdr"
      "herdr-copy-mode-source"
      "himalaya-mcp"
      "inference-optimisation-skill-source"
      "llm-agents"
      "mux"
      "newrelic-mcp"
      "nix-config"
      "omarchy-backgrounds"
      "outlook-mcp"
      "pi-source"
      "pilot-reviews"
      "tor-mcp"
      "trade-tariff-tools"
    ];

    # Floating upstream sources with local patches, substituteInPlace hooks,
    # or manual dependency hashes. Excluded from routine `just update`;
    # bump deliberately by name (`just update <input>`) or `--group patched`.
    patched = [
      "agent-bus"
      "arxiv-scanner-source"
      "mcp-dap-source"
      "omarchy"
      "omarchy-calendar-source"
      "omarchy-emojis-source"
      "omarchy-github-source"
      "omarchy-herdr-source"
      "omarchy-local-ai"
      "omarchy-notification-center-source"
      "omarchy-spotify-source"
      "omarchy-weather-source"
      "omarchy-webcam-source"
      "omastats-source"
      "opencode-source"
      "pi-mcp-adapter-source"
      "pi-prompt-history-source"
      "slack-mcp-source"
      "telegram-mcp-source"
      "ttfx-source"
    ];

    # Fixed commits or release tags in flake.nix; edit flake.nix deliberately to upgrade.
    pinned = [
      "agent-browser-source"
      "hermes-agent"
      "hex"
      "mcp-remote-go-source"
      "omarchy-greeter"
    ];
  };

  rootInputs = builtins.sort builtins.lessThan (
    builtins.filter (name: name != "self") (builtins.attrNames inputs)
  );
  classified = builtins.concatLists (builtins.attrValues groups);
  uniqueClassified = lib.unique classified;
  missing = lib.subtractLists uniqueClassified rootInputs;
  extra = lib.subtractLists rootInputs uniqueClassified;
  duplicates = lib.filter (name: (lib.count (x: x == name) classified) > 1) uniqueClassified;
in
assert lib.assertMsg (
  missing == [ ]
) "Unclassified flake inputs in flake/input-groups.nix: ${lib.concatStringsSep ", " missing}";
assert lib.assertMsg (
  extra == [ ]
) "Unknown flake inputs in flake/input-groups.nix: ${lib.concatStringsSep ", " extra}";
assert lib.assertMsg (
  duplicates == [ ]
) "Duplicate flake inputs in flake/input-groups.nix: ${lib.concatStringsSep ", " duplicates}";
{
  inherit groups;
  routine = groups.system ++ groups.flakes;
  mcpManaged = [ "brave-search-release" ];
}
