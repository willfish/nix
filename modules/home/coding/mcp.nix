{
  config,
  lib,
  pkgs,
  ...
}:
let
  braveCdpEndpoint = "http://127.0.0.1:9222";
  inherit (import ./mcp-catalogue.nix { inherit config pkgs; }) servers;
  enabled = name: builtins.any (server: server.name == name) servers;
  agentBrowser = pkgs.local.agent-browser;
  mcpDapServer = pkgs.local.mcp-dap-server;
  optionalField =
    type:
    lib.mkOption {
      type = lib.types.nullOr type;
      default = null;
    };
in
{
  options.coding.mcp.additionalServers = lib.mkOption {
    type = lib.types.listOf (
      lib.types.submodule {
        options = with lib.types; {
          name = lib.mkOption { type = str; };
          enabled = lib.mkOption {
            type = bool;
            default = true;
          };
          description = optionalField str;
          wrapper = optionalField str;
          url = optionalField str;
          toolTimeout = optionalField ints.positive;
        };
      }
    );
    default = [ ];
    description = "Additional MCP registrations. The module adding a registration provides its wrapper if needed.";
  };

  config = {
    home.packages = [
      pkgs.local.mcp-nixos
    ]
    ++ lib.optional (config.features.visibleBrowser || config.features.headlessBrowser) agentBrowser
    ++ lib.optional (enabled "dap") mcpDapServer;

    home.file.".local/bin/mcp-agent-browser" = lib.mkIf (enabled "browser") {
      executable = true;
      text = ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail

        if ! ${pkgs.curl}/bin/curl --fail --silent --show-error --max-time 2 \
          ${lib.escapeShellArg "${braveCdpEndpoint}/json/version"} >/dev/null; then
          echo "Visible Brave CDP endpoint is unavailable at ${braveCdpEndpoint}; refusing to launch another browser" >&2
          exit 1
        fi

        export AGENT_BROWSER_CDP=${lib.escapeShellArg braveCdpEndpoint}
        export AGENT_BROWSER_SESSION="''${AGENT_BROWSER_SESSION:-mcp-visible-brave}"
        export AGENT_BROWSER_PIN_TAB=1
        export AGENT_BROWSER_CONTENT_BOUNDARIES=1
        export AGENT_BROWSER_MAX_OUTPUT=50000
        export AGENT_BROWSER_NO_AUTO_DIALOG=1

        exec ${agentBrowser}/bin/agent-browser mcp --tools core
      '';
    };

    # The launcher sizes this shared slice from the executing host's RAM before
    # starting any process. Detached daemons inherit it; visible Brave does not.
    systemd.user.slices.agent-browser = lib.mkIf pkgs.stdenv.isLinux {
      Unit.Description = "Bounded browser automation";
      Slice = {
        MemoryAccounting = true;
        MemoryHigh = "3G";
        MemoryMax = "4G";
        MemorySwapMax = "256M";
      };
    };

    home.file.".local/bin/mcp-nixos" = {
      executable = true;
      text = ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail

        exec ${pkgs.local.mcp-nixos}/bin/mcp-nixos
      '';
    };

    home.file.".local/bin/mcp-dap" = lib.mkIf (enabled "dap") {
      executable = true;
      text = ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail

        export PATH=${lib.escapeShellArg "${pkgs.delve}/bin"}:"$PATH"
        exec ${mcpDapServer}/bin/mcp-dap-server
      '';
    };
  };
}
