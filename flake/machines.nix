{
  inputs,
  mkPkgs,
  overlay,
}:
let
  inherit (inputs)
    home-manager
    nix-config
    sops-nix
    agent-bus
    ;
  inherit (inputs.nixpkgs) lib;
  linux = "x86_64-linux";
  darwin = "aarch64-darwin";

  upstreamSources = {
    arxivScanner = inputs.arxiv-scanner-source;
    herdrCopyMode = inputs.herdr-copy-mode-source;
    inferenceOptimisationSkill = inputs.inference-optimisation-skill-source;
    omapager = inputs.omapager-source;
    omarchyCalendar = inputs.omarchy-calendar-source;
    omarchyEmojis = inputs.omarchy-emojis-source;
    omarchySpotify = inputs.omarchy-spotify-source;
    omarchyWeather = inputs.omarchy-weather-source;
  };
  commonHomeModules = [
    {
      _module.args = {
        inherit upstreamSources;
        inherit (inputs) omarchy-local-ai;
      };
    }
    inputs.nix-index-database.homeModules.default
    sops-nix.homeManagerModules.sops
  ];
  # Standalone consumers cannot select imports using pkgs, which Home Manager
  # resolves after collecting imports. Gate the Linux definitions instead.
  linuxHomeModule =
    path:
    args@{ pkgs, ... }:
    let
      file = toString path;
      module = lib.modules.unifyModuleSyntax file file (
        lib.modules.applyModuleArgsIfFunction file (import path) args
      );
    in
    module
    // {
      imports = map linuxHomeModule module.imports;
      config = lib.mkMerge [
        # pkgs itself is resolved through _module.args.
        (lib.optionalAttrs (module.config ? _module) { inherit (module.config) _module; })
        (lib.mkIf pkgs.stdenv.isLinux (removeAttrs module.config [ "_module" ]))
      ];
    };
  darwinPublicHomeModules = [
    ../modules/home/core/public-darwin.nix
    ../modules/home/core/public-install.nix
  ];
  standalonePublicHomeModules =
    commonHomeModules
    ++ darwinPublicHomeModules
    ++ [
      (linuxHomeModule ../modules/home/desktop)
      (linuxHomeModule ../modules/home/coding/antigravity-cli.nix)
    ];
  relayHomeDirectory = "/Users/william";
  ownerHomes = {
    andromeda = ../machines/andromeda/home.nix;
    foundation = ../machines/foundation/home.nix;
    terminus = ../machines/terminus/home.nix;
    relay = ../machines/relay/home.nix;
  };
  mkHome =
    {
      username,
      homeDirectory,
      sourceDirectory ? "${homeDirectory}/.dotfiles",
      system ? linux,
      privateEnabled ? false,
      hostName ? null,
      modules ? [ ],
    }:
    let
      hostKey = if hostName == null then "" else hostName;
      isDarwin = lib.hasSuffix "-darwin" system;
      isOwnerRelay = privateEnabled && hostName == "relay";
      # The Relay system carries this exact user's home generation.
      canonicalRelayHome =
        system == darwin
        && username == "william"
        && homeDirectory == relayHomeDirectory
        && sourceDirectory == "${relayHomeDirectory}/.dotfiles"
        && modules == [ ];
      composition =
        if privateEnabled then
          [ (ownerHomes.${hostKey} or ../modules/home/owner/portable.nix) ]
        else if isDarwin then
          darwinPublicHomeModules
        else
          [ ../machines/public-laptop/home.nix ];
    in
    if isOwnerRelay && !canonicalRelayHome then
      throw "The private Relay home must match the paired nix-darwin generation. Use homeConfigurations.\"william@relay\" and deploy it with darwinConfigurations.relay."
    else if privateEnabled && isDarwin && !isOwnerRelay then
      throw "Private Darwin homes are supported only as part of the paired Relay configuration."
    else
      home-manager.lib.homeManagerConfiguration {
        pkgs = mkPkgs system;
        extraSpecialArgs =
          lib.optionalAttrs privateEnabled { inherit inputs; }
          // lib.optionalAttrs isOwnerRelay {
            darwinConfig = inputs.self.darwinConfigurations.relay.config;
          };
        modules =
          commonHomeModules
          ++ composition
          ++ [
            {
              home = { inherit username homeDirectory; };
              dotfiles.sourceDirectory = sourceDirectory;
            }
          ]
          ++ modules;
      };
  ownerHome =
    hostName:
    mkHome {
      inherit hostName;
      username = "william";
      privateEnabled = true;
      system = if hostName == "relay" then darwin else linux;
      homeDirectory = if hostName == "relay" then relayHomeDirectory else "/home/william";
    };
  linuxModules = [
    sops-nix.nixosModules.sops
    nix-config.nixosModules.default
    {
      nixpkgs = {
        config.allowUnfree = true;
        overlays = [ overlay ];
      };
    }
  ];
in
{
  flake = {
    lib = { inherit mkHome; };
    homeModules.default =
      { pkgs, ... }:
      {
        imports = standalonePublicHomeModules;
        home = {
          username = lib.mkDefault "william";
          homeDirectory = lib.mkDefault (
            if pkgs.stdenv.isDarwin then relayHomeDirectory else "/home/william"
          );
        };
      };

    nixosConfigurations = {
      andromeda = lib.nixosSystem {
        system = linux;
        modules = linuxModules ++ [ ../machines/andromeda/system.nix ];
      };
      foundation = lib.nixosSystem {
        system = linux;
        modules = linuxModules ++ [ ../machines/foundation/system.nix ];
        specialArgs = { inherit (inputs) nixos-hardware; };
      };
      terminus = lib.nixosSystem {
        system = linux;
        specialArgs.immichPkgs = inputs.nixpkgs-unstable.legacyPackages.${linux};
        modules = linuxModules ++ [
          agent-bus.nixosModules.default
          ../machines/terminus/system.nix
        ];
      };
    };

    darwinConfigurations.relay = inputs.nix-darwin.lib.darwinSystem {
      specialArgs = {
        homeConfiguration = inputs.self.homeConfigurations."william@relay".config;
        sopsInstaller = sops-nix.packages.${darwin}.sops-install-secrets;
      };
      modules = [
        { nixpkgs.pkgs = mkPkgs darwin; }
        sops-nix.darwinModules.sops
        nix-config.darwinModules.default
        ../machines/relay/system.nix
      ];
    };

    homeConfigurations = {
      "william@andromeda" = ownerHome "andromeda";
      "william@foundation" = ownerHome "foundation";
      "william@terminus" = ownerHome "terminus";
      "william@relay" = ownerHome "relay";
      # Reference home; the public installer supplies the actual identity.
      laptop = mkHome {
        username = "laptop";
        homeDirectory = "/home/laptop";
      };
    };
  };
}
