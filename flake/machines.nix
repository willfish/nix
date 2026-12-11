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
    pilot
    ;
  inherit (inputs.nixpkgs) lib;
  linux = "x86_64-linux";
  darwin = "aarch64-darwin";

  upstreamSources = {
    arxivScanner = inputs.arxiv-scanner-source;
    herdrCopyMode = inputs.herdr-copy-mode-source;
    inferenceOptimisationSkill = inputs.inference-optimisation-skill-source;
    omarchyCalendar = inputs.omarchy-calendar-source;
    omarchyEmojis = inputs.omarchy-emojis-source;
    omarchyGithub = inputs.omarchy-github-source;
    omarchyHerdr = inputs.omarchy-herdr-source;
    omarchyNotificationCenter = inputs.omarchy-notification-center-source;
    omarchySpotify = inputs.omarchy-spotify-source;
    omarchyWeather = inputs.omarchy-weather-source;
    omarchyWebcam = inputs.omarchy-webcam-source;
    omastats = inputs.omastats-source;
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
  hosts = {
    andromeda = {
      system = linux;
      homeDirectory = "/home/william";
      homeModule = ../machines/andromeda/home.nix;
    };
    foundation = {
      system = linux;
      homeDirectory = "/home/william";
      homeModule = ../machines/foundation/home.nix;
    };
    terminus = {
      system = linux;
      homeDirectory = "/home/william";
      homeModule = ../machines/terminus/home.nix;
    };
    relay = {
      system = darwin;
      homeDirectory = "/Users/william";
      homeModule = ../machines/relay/home.nix;
    };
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
      isOwnerRelay = privateEnabled && hostName == "relay";
      host = hosts.${hostName};
      ownerSystem = host.system;
      ownerHomeDirectory = host.homeDirectory;
      ownerIdentityMatches =
        system == ownerSystem && username == "william" && homeDirectory == ownerHomeDirectory;
      # The Relay system carries this exact home generation.
      relayHomeMatches = sourceDirectory == "${hosts.relay.homeDirectory}/.dotfiles" && modules == [ ];
      composition = if privateEnabled then host.homeModule else ../machines/public-laptop/home.nix;
    in
    if !privateEnabled && system != linux then
      throw "The public laptop home is supported only on ${linux} (requested ${system})."
    else if privateEnabled && (hostName == null || !builtins.hasAttr hostName hosts) then
      throw "No named owner home for ${
        if hostName == null then "an unspecified host" else "'${hostName}'"
      }. Use the public laptop home on ${linux} (install-home --public)."
    else if privateEnabled && !ownerIdentityMatches then
      throw "The '${hostName}' owner home requires william at ${ownerHomeDirectory} on ${ownerSystem}."
    else if isOwnerRelay && !relayHomeMatches then
      throw "The private Relay home must match the paired nix-darwin generation. Use homeConfigurations.\"william@relay\" and deploy it with darwinConfigurations.relay."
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
          ++ [
            composition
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
      inherit (hosts.${hostName}) system homeDirectory;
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
  targetsFor =
    output: target: configs:
    lib.mapAttrsToList (name: configuration: {
      system = configuration.pkgs.stdenv.hostPlatform.system;
      attr = "${output}.${lib.strings.escapeNixIdentifier name}.${target}";
    }) configs;
in
{
  flake = {
    lib = {
      inherit mkHome hosts;
      updateConfig = import ./input-groups.nix { inherit inputs lib; };
      # Exact derivation targets for evaluation everywhere and native builds.
      configurationTargets =
        with inputs.self;
        targetsFor "homeConfigurations" "activationPackage" homeConfigurations
        ++ targetsFor "nixosConfigurations" "config.system.build.toplevel" nixosConfigurations
        ++ targetsFor "darwinConfigurations" "system" darwinConfigurations;
    };

    nixosConfigurations = {
      andromeda = lib.nixosSystem {
        system = hosts.andromeda.system;
        modules = linuxModules ++ [ ../machines/andromeda/system.nix ];
      };
      foundation = lib.nixosSystem {
        system = hosts.foundation.system;
        modules = linuxModules ++ [ ../machines/foundation/system.nix ];
        specialArgs = { inherit (inputs) nixos-hardware; };
      };
      terminus = lib.nixosSystem {
        system = hosts.terminus.system;
        specialArgs.immichPkgs = inputs.nixpkgs-unstable.legacyPackages.${linux};
        modules = linuxModules ++ [
          agent-bus.nixosModules.default
          pilot.nixosModules.hub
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

    homeConfigurations =
      lib.mapAttrs' (name: _: lib.nameValuePair "william@${name}" (ownerHome name)) hosts
      // {
        # Reference home; the public installer supplies the actual identity.
        laptop = mkHome {
          username = "laptop";
          homeDirectory = "/home/laptop";
        };
      };
  };
}
