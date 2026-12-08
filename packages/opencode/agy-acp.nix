{
  fetchurl,
  lib,
  nodejs,
  runCommand,
}:
let
  version = "0.1.17";
  plugin = fetchurl {
    url = "https://registry.npmjs.org/agy-acp-opencode-provider/-/agy-acp-opencode-provider-${version}.tgz";
    hash = "sha512-nvqkb7NDDROm8AZtD5NrQBkbNyQ1SzSHuJkeCDehPoY4wmoPqW1jW1wpfImcZaYAbn2h+rvJx0R1bbS9RSYNtg==";
  };
  # OpenCode supplies @opencode/plugin from its own runtime.
  aiSdk = fetchurl {
    url = "https://registry.npmjs.org/@ai-sdk/provider/-/provider-3.0.19.tgz";
    hash = "sha512-5lWq7zSfRaU5ylDESn3sDQjgGl2AI1vjZKO/6JY3aFW70ct4zcP1kN+ZUYOuTXr28fVsYbyu2YFhddLdIgQFZQ==";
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
