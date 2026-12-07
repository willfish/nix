{
  fetchurl,
  lib,
  nodejs,
  runCommand,
}:
let
  version = "0.1.14";
  plugin = fetchurl {
    url = "https://registry.npmjs.org/agy-acp-opencode-provider/-/agy-acp-opencode-provider-${version}.tgz";
    hash = "sha512-kHJA7uHhqPhfKas0ugYFwLUpjizaZrMvaLNo4PxaDC3S4AIywhQIrkUlDw3D7gKA6bjj59Sf9ffVtrsQqBIZ6w==";
  };
  # OpenCode supplies @opencode/plugin from its own runtime.
  aiSdk = fetchurl {
    url = "https://registry.npmjs.org/@ai-sdk/provider/-/provider-3.0.8.tgz";
    hash = "sha512-oGMAgGoQdBXbZqNG0Ze56CHjDZ1IDYOwGYxYjO5KLSlz5HiNQ9udIXsPZ61VWaHGZ5XW/jyjmr6t2xz2jGVwbQ==";
  };
in
runCommand "opencode-agy-acp-${version}" { } ''
  mkdir -p "$out/node_modules/@ai-sdk/provider"
  tar -xzf ${plugin} -C "$out" --strip-components=1
  tar -xzf ${aiSdk} -C "$out/node_modules/@ai-sdk/provider" --strip-components=1

  # agy rejects the legacy tool name in systemPrompt.append with a misleading 429
  # (google-antigravity/antigravity-cli#1684). Replay affected history as prompt
  # content instead, and start fresh ACP sessions rather than loading old appends.
  substituteInPlace "$out/src/index.ts" \
    --replace-fail 'installHooksPlugin(config.geminiHome)' \
      'installHooksPlugin(config.geminiHome, { nodeBinary: "${lib.getExe nodejs}" })' \
    --replace-fail 'installMcpConfig(config.geminiHome, { eagerTools:' \
      'installMcpConfig(config.geminiHome, { nodeBinary: "${lib.getExe nodejs}", eagerTools:' \
    --replace-fail 'if (replayHistory) replayHistoryInSystemPrompt = true;' \
      'if (replayHistory?.includes("tools.opencode.session_move")) return systemPromptMeta;
              if (replayHistory) replayHistoryInSystemPrompt = true;' \
    --replace-fail '"opencode-sync-state.json"' '"opencode-sync-state-v2.json"'

  # Keep OpenCode provider and MCP credentials out of the agy subprocess.
  substituteInPlace "$out/src/acp/connection.ts" \
    --replace-fail '{ ...process.env }' 'Object.fromEntries(
      Object.entries(process.env).filter(([key]) =>
        /^(HOME|PATH|USER|LOGNAME|SHELL|LANG|LANGUAGE|TMPDIR|DISPLAY|WAYLAND_DISPLAY|DBUS_SESSION_BUS_ADDRESS|SSL_CERT_FILE|SSL_CERT_DIR|NIX_SSL_CERT_FILE)$/.test(key) ||
        /^(LC_|XDG_)/.test(key) ||
        /^(https?|all|no)_proxy$/i.test(key)
      )
    )'
''
