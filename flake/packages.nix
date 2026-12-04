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
      sharedPackages = [
        "activation-dbus"
        "agent-browser"
        "agent-usage"
        "arxiv-mcp"
        "arxiv-status"
        "audiobook-library"
        "audit-skills"
        "aws-access-portal"
        "brave"
        "brave-search-mcp-server"
        "check-flake-lock-update"
        "claude-code"
        "cliamp"
        "color-contrast"
        "daily-agenda"
        "daily-launcher"
        "darwin-deployment"
        "ecs"
        "git-branches"
        "git-cleanup"
        "github-notification-watch"
        "herdr"
        "hermes-agent"
        "hermes-config"
        "himalaya-mcp"
        "import-omarchy-community"
        "launcher-projects"
        "mcp-dap-server"
        "mcp-nixos"
        "mcp-remote-go"
        "mcp-update"
        "mux"
        "newrelic-mcp"
        "nix-storage-report"
        "opencode"
        "opencode-adapt"
        "outlook-mcp"
        "pi"
        "pi-config"
        "pi-mcp-adapter"
        "pi-prompt-history"
        "pi-token-report"
        "private-access-probe"
        "prompt-capture-mitm"
        "read-sops-secret"
        "repo-tools"
        "skill-tools"
        "slack-mcp-server"
        "slack-session"
        "standup-recap"
        "tailscale"
        "telegram-login"
        "telegram-mcp"
        "theme-menu"
        "totp-from-sops"
        "totp-sops-import"
        "upstream-status"
        "wallpaper-cycle"
        "wtclean"
        "youtube-extract"
      ];
      linuxPackages = [
        "antigravity-cli"
        "arxiv-library"
        "audio-controls"
        "book-library"
        "discord-themed"
        "herdr-app"
        "herdr-notification-focus"
        "herdr-sleep-inhibit"
        "hex-voice"
        "login-theme-apply"
        "memscope"
        "newrelic-brief"
        "nm-auto-secret-agent"
        "omapager-tools"
        "panel-settings"
        "slack-themed"
        "telegram-themed"
        "tor-mcp"
        "ttfx"
      ];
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
        lib.getAttrs (
          sharedPackages ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux linuxPackages
        ) pkgs.local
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
