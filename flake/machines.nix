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
  publicHomeModules = [
    { _module.args.omarchy-local-ai = inputs.omarchy-local-ai; }
    { _module.args = { inherit upstreamSources; }; }
    inputs.nix-index-database.homeModules.default
    sops-nix.homeManagerModules.sops
    inputs.hex.homeManagerModules.hex
    ../home
  ];
  privateHomeModules = [
    nix-config.homeModules.default
    agent-bus.homeManagerModules.default
    (
      { lib, pkgs, ... }:
      {
        # The pinned private modules consume the package as a module argument.
        _module.args.readSopsSecret = pkgs.local.read-sops-secret;
        programs.pi-agent-bus.package = lib.mkDefault (
          pkgs.applyPatches {
            name = "pi-switchboard-herdr-app";
            src = agent-bus.packages.${pkgs.stdenv.hostPlatform.system}.pi-extension;
            patches = [ ../packages/pi/agent-bus-herdr-app.patch ];
          }
        );
      }
    )
    ../home/private.nix
    inputs.pilot-reviews.homeManagerModules.default
    ../home/user/pilot-reviews.nix
  ];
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
    home-manager.lib.homeManagerConfiguration {
      pkgs = mkPkgs system;
      modules =
        publicHomeModules
        ++ lib.optionals privateEnabled privateHomeModules
        ++ [
          {
            home = { inherit username homeDirectory; };
            dotfiles = { inherit privateEnabled sourceDirectory; };
          }
        ]
        ++ modules;
      # A coincidental hostname must not select owner hardware or services.
      extraSpecialArgs.hostName = if privateEnabled then hostName else null;
    };
  linuxHome =
    hostName:
    home-manager.lib.homeManagerConfiguration {
      pkgs = mkPkgs linux;
      modules = publicHomeModules ++ privateHomeModules;
      extraSpecialArgs = { inherit hostName; };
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
    homeModules.default = {
      imports = publicHomeModules;
      dotfiles.privateEnabled = lib.mkDefault false;
    };

    nixosConfigurations = {
      andromeda = lib.nixosSystem {
        system = linux;
        modules = linuxModules ++ [ ../system/andromeda/configuration.nix ];
      };
      foundation = lib.nixosSystem {
        system = linux;
        modules = linuxModules ++ [ ../system/foundation/configuration.nix ];
        specialArgs = { inherit (inputs) nixos-hardware; };
      };
      terminus = lib.nixosSystem {
        system = linux;
        specialArgs.immichPkgs = inputs.nixpkgs-unstable.legacyPackages.${linux};
        modules = linuxModules ++ [
          agent-bus.nixosModules.default
          ../system/terminus/configuration.nix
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
        ../system/darwin/relay.nix
      ];
    };

    homeConfigurations = {
      "william@andromeda" = linuxHome "andromeda";
      "william@foundation" = linuxHome "foundation";
      "william@terminus" = linuxHome "terminus";
      "william@relay" = home-manager.lib.homeManagerConfiguration {
        pkgs = mkPkgs darwin;
        modules = publicHomeModules ++ privateHomeModules ++ [ { dotfiles.role = "automation"; } ];
        extraSpecialArgs = {
          hostName = "relay";
          # The pinned private module takes its SOPS package from this system.
          darwinConfig = inputs.self.darwinConfigurations.relay.config;
        };
      };
      # Reference home; the public installer supplies the actual identity.
      laptop = mkHome {
        username = "laptop";
        homeDirectory = "/home/laptop";
      };
    };
  };
}
