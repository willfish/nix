{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config) features;
in
{
  imports = [
    inputs.nix-config.homeModules.default
    ./owner/git.nix
    ./owner/harness.nix
    ./owner/mcp.nix
    ./nas/arxiv-library.nix
    ./nas/book-library.nix
    ./personal/hermes-options.nix
  ];

  options.dotfiles = {
    darwinSystemServices = lib.mkEnableOption "paired nix-darwin services for this home";

    darwinDaemons = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = { };
      description = "Unprivileged launchd job specifications consumed by nix-darwin.";
    };
  };

  config = {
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
      ++ lib.optional features.personal "workstation";
      hermesEnvironment = features.hermes;
      darwinSystemService = config.dotfiles.darwinSystemServices;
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
