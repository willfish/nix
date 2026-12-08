{
  config,
  lib,
  pkgs,
  ...
}:
let
  llmMcps = import ./mcp-catalogue.nix { inherit config pkgs; };
  # agy reads global MCP servers from this file. It lists every tool name in
  # the system prompt and loads schemas lazily through call_mcp_tool.
  mcpServers = builtins.listToAttrs (
    map (server: {
      inherit (server) name;
      value =
        if llmMcps.isHttp server then
          { inherit (server) url; }
        else
          { command = llmMcps.commandFor server; };
    }) llmMcps.servers
  );
in
{
  home.packages = [ pkgs.local.antigravity-cli ];

  coding.opencode.defaultModel = lib.mkDefault "agy-acp/gemini-4-neon";
  coding.opencode.extraPlugins = [
    {
      package = "${pkgs.local.opencode-agy-acp}";
      options.agyBinary = lib.getExe pkgs.local.antigravity-cli;
    }
  ];

  home.file = {
    ".gemini/config/mcp_config.json".text = builtins.toJSON { inherit mcpServers; };
    ".gemini/config/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/AGENTS.md";
    ".gemini/config/skills".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/skills";
    ".pi/agent/extensions/pi-agy-acp".source = pkgs.local.pi-agy-acp;
  };
}
