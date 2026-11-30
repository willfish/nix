{ config, pkgs }:
let
  mcpCommand = name: "${config.home.homeDirectory}/.local/bin/${name}";
  serverDefaults = {
    toolTimeout = 120;
  };
in
rec {
  # The catalogue drives wrapper installation and harness registration.
  servers = builtins.filter (server: server.enabled) (
    [
      {
        name = "browser";
        description = "Control the existing visible browser";
        enabled = config.features.visibleBrowser;
        wrapper = "mcp-agent-browser";
      }
      {
        name = "nixos";
        description = "Nix packages, options, flakes and documentation";
        enabled = true;
        wrapper = "mcp-nixos";
      }
      {
        name = "dap";
        description = "Native debugger sessions";
        enabled = config.features.development;
        wrapper = "mcp-dap";
      }
    ]
    ++ map (pkgs.lib.filterAttrs (_: value: value != null)) config.coding.mcp.additionalServers
  );

  isHttp = server: server ? url;
  commandFor = server: mcpCommand server.wrapper;

  piServers = builtins.listToAttrs (
    map (server: {
      inherit (server) name;
      value = (if isHttp server then { inherit (server) url; } else { command = commandFor server; }) // {
        lifecycle = "lazy";
        directTools = false;
        protocolVersion = "legacy";
        requestTimeoutMs = (server.toolTimeout or serverDefaults.toolTimeout) * 1000;
      };
    }) servers
  );
}
