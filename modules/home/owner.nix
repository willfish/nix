{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (config) features;
in
{
  imports = [
    inputs.nix-config.homeModules.default
    inputs.agent-bus.homeManagerModules.default
    ./owner/git.nix
    ./owner/harness.nix
    ./owner/mcp.nix
    ./owner/opencode.nix
    ./owner/pi.nix
    ./nas/arxiv-library.nix
    ./nas/book-library.nix
    ./personal/hermes-options.nix
  ];

  options.dotfiles = {
    capabilities =
      lib.genAttrs
        [
          "hermes"
          "knowledgeBase"
          "work"
        ]
        (
          feature:
          lib.mkOption {
            type = lib.types.bool;
            readOnly = true;
            default = features.${feature};
            description = "Compatibility value for the pinned private ${feature} integration.";
          }
        );

    publicModuleRoot = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = ./owner;
      description = "Directory containing the interfaces imported by the pinned private modules.";
    };

    llmScriptRoot = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = "${../../home/config/llm}/scripts";
      description = "Optional public script fallback for the pinned private LLM modules.";
    };

    darwinSystemServices = lib.mkEnableOption "paired nix-darwin services for this home";

    darwinDaemons = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = { };
      description = "Unprivileged launchd job specifications consumed by nix-darwin.";
    };
  };

  config = {
    _module.args = {
      # The pinned Hermes and knowledge-base modules still take this argument.
      hostName = config.machine.name;
      readSopsSecret = pkgs.local.read-sops-secret;
    };

    privateConfig = {
      secretGroups = [
        "coding"
        "search"
      ]
      ++ lib.optional features.work "work"
      ++ lib.optional features.accounting "accounting"
      ++ lib.optional features.email "email"
      ++ lib.optional features.telegram "telegram"
      ++ lib.optional features.personal "personal"
      ++ lib.optional (features.nas || features.personal) "nas"
      ++ lib.optional features.personal "legacy";
      hermesEnvironment = features.hermes;
      darwinSystemService = config.dotfiles.darwinSystemServices;
    };

    programs.pi-agent-bus = {
      enable = lib.mkDefault true;
      package = lib.mkDefault (
        pkgs.applyPatches {
          name = "pi-switchboard-herdr-app";
          src = inputs.agent-bus.packages.${pkgs.stdenv.hostPlatform.system}.pi-extension;
          patches = [ ../../packages/pi/agent-bus-herdr-app.patch ];
        }
      );
    };

    dotfiles.neovimInitFile = lib.mkIf (
      config.privateConfig.editorInit != null
    ) config.privateConfig.editorInit;

    nas.arxiv.mode = lib.mkDefault "client";
    nas.books.mode = lib.mkDefault "client";

    xdg.configFile = {
      "btop/btop.conf".force = true;
      "btop/themes/host.theme".force = true;
    };

    assertions = [
      {
        assertion = !features.knowledgeBase || features.work;
        message = "Knowledge collection requires work integrations.";
      }
    ];
  };
}
