{ inputs, ... }:
let
  updateConfig = import ./input-groups.nix {
    inherit inputs;
    inherit (inputs.nixpkgs) lib;
  };
in
{
  perSystem =
    { lib, pkgs, ... }:
    let
      localPackages = lib.filterAttrs (_: lib.isDerivation) pkgs.local;
      maintenancePackages = {
        check-configurations = pkgs.writeShellApplication {
          name = "check-configurations";
          meta.description = "Evaluate fleet configurations and optionally build native targets";
          runtimeInputs = [
            pkgs.jq
            pkgs.nix
          ];
          text = scriptBody ../scripts/check-configurations;
        };
        check-relay = pkgs.writeShellApplication {
          name = "check-relay";
          meta.description = "Build Darwin configurations from this checkout on Relay";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gnutar
            pkgs.jq
            pkgs.nix
            pkgs.openssh
          ];
          text = scriptBody ../scripts/check-relay;
        };
        refresh-dependency-hashes = pkgs.writeShellApplication {
          name = "refresh-dependency-hashes";
          meta.description = "Refresh dependency cache hashes for the current flake lock";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gawk
            pkgs.nix
          ];
          text = scriptBody ../scripts/refresh-dependency-hashes.sh;
        };
        update = pkgs.writeShellApplication {
          name = "update";
          meta.description = "Update routine flake inputs safely, refresh dependency hashes, and validate configurations";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gh
            pkgs.git
            pkgs.jq
            pkgs.nix
            pkgs.local.mcp-update
            pkgs.local.upstream-status
            maintenancePackages.check-configurations
            maintenancePackages.refresh-dependency-hashes
          ];
          runtimeEnv.INPUT_GROUPS_JSON = pkgs.writeText "input-groups.json" (builtins.toJSON updateConfig);
          text = scriptBody ../scripts/update;
        };
      };
      scriptBody =
        path:
        lib.removePrefix "set -euo pipefail\n" (
          lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile path)
        );
    in
    {
      packages =
        localPackages
        // maintenancePackages
        //
          lib.mapAttrs' (name: package: lib.nameValuePair "theme-${name}" package)
            (import ../modules/home/desktop/themes/omarchy.nix { inherit lib pkgs; }).packages;
      apps = lib.mapAttrs (name: package: {
        type = "app";
        program = "${package}/bin/${name}";
        meta = { inherit (package.meta) description; };
      }) maintenancePackages;
    };
}
