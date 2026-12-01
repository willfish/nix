{
  config,
  lib,
  pkgs,
  piThemeArgs,
  ...
}:
let
  piConfig = pkgs.local.pi-config;
  llmMcps = import ./mcp-catalogue.nix { inherit config pkgs; };
  mcpAdapter = pkgs.local.pi-mcp-adapter;
  promptHistory = pkgs.local.pi-prompt-history;
  piRoot = ../../../home/config/pi;
  # Preserve sibling imports in the store, not just in Home Manager's symlink tree.
  piExtensions = piRoot + "/extensions";
  promptCaptureBin =
    if config.features.promptCapture then
      "${import ./prompt-capture.nix { inherit pkgs; }}/bin/prompt-capture"
    else
      "";
in
{
  options.coding.pi = {
    wrapperInit = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Shell initialization run before the Pi wrapper starts Pi.";
    };
    extraMcpServers = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = { };
      description = "Additional MCP servers for Pi.";
    };
  };

  config = {
    home.packages = [ pkgs.local.pi ];

    # Follow terminal appearance with the host's theme pair. Explicit CLI theme
    # flags take precedence. With CAPTURE_PROMPTS set, run behind mitmproxy that
    # logs every request/response to $XDG_STATE_HOME/prompt-capture/pi.jsonl.
    home.file.".local/bin/pi" = {
      executable = true;
      text = ''
        #!${pkgs.bash}/bin/bash
        set -euo pipefail

        ${config.coding.pi.wrapperInit}

        if [ -n "''${CAPTURE_PROMPTS:-}" ] && [ "''${CAPTURE_PROMPTS:-}" != "0" ]; then
          # Accept only authority spellings unchanged by WHATWG URL parsing.
          # Other forms disable bus participation for capture, never rewrite the
          # caller's URL. Empty URLs use the client's effective default.
          if ! bus_host="$(${piConfig}/bin/pi-capture-bus-host 2>/dev/null)"; then
            bus_host=""
          fi
          if [ -n "$bus_host" ]; then
            export NO_PROXY="''${NO_PROXY:+$NO_PROXY,}''${no_proxy:+$no_proxy,}$bus_host"
            export no_proxy="$NO_PROXY"
          else
            # Parser errors or unsupported host forms must not expose bus traffic.
            export PI_AGENT_BUS_ENABLED=0
          fi
          unset bus_host
          capture_bin=${lib.escapeShellArg promptCaptureBin}
          if [ -z "$capture_bin" ] && [ -x "$HOME/.local/bin/prompt-capture" ]; then
            capture_bin="$HOME/.local/bin/prompt-capture"
          fi
          if [ -z "$capture_bin" ]; then
            capture_bin="$(command -v prompt-capture 2>/dev/null || true)"
          fi
          if [ -z "$capture_bin" ]; then
            echo "CAPTURE_PROMPTS requires features.promptCapture = true or prompt-capture on PATH" >&2
            exit 1
          fi
          exec "$capture_bin" pi -- ${pkgs.local.pi}/bin/pi ${piThemeArgs} "$@"
        fi

        exec ${pkgs.local.pi}/bin/pi ${piThemeArgs} "$@"
      '';
    };

    # OpenCode console-disabled ids, and known non-4.7 Grok ids, stay out of
    # /model for Go and xAI. The id list is static, so a later model still appears.
    home.file.".pi/agent/hidden-models.json".source = piRoot + "/hidden-models.json";
    home.file.".pi/agent/extensions/hidden-models.ts".source = piExtensions + "/hidden-models.ts";
    home.file.".pi/agent/extensions/pi-qwen.ts".source = piExtensions + "/pi-qwen.ts";
    home.file.".pi/agent/extensions/mcp".source = "${mcpAdapter}/lib/node_modules/pi-mcp-adapter";
    home.file.".pi/agent/extensions/herdr-ui.ts".source = piExtensions + "/herdr-ui.ts";
    home.file.".pi/agent/extensions/herdr-model.ts".source = piExtensions + "/herdr-model.ts";
    home.file.".pi/agent/extensions/herdr-tab.ts".source = piExtensions + "/herdr-tab.ts";
    home.file.".pi/agent/extensions/context-window.ts".source = piExtensions + "/context-window.ts";
    home.file.".pi/agent/extensions/usage.ts".source = piExtensions + "/usage.ts";
    home.file.".pi/agent/extensions/skill-catalog".source = piExtensions + "/skill-catalog";
    # Observational memory with Jev. Package and home default off; /om on
    # enables a session. Not a chat model: System One is called directly.
    home.file.".pi/agent/extensions/pi-observational-memory-jev".source =
      piExtensions + "/pi-observational-memory-jev";
    home.file.".pi/agent/extensions/reading-policy.ts".source = piExtensions + "/reading-policy.ts";
    home.file.".pi/agent/extensions/orchestrator-addendum.ts".source =
      piExtensions + "/orchestrator-addendum.ts";
    # /nuke hands the open session to the agent, which deletes its artifacts and then exits.
    home.file.".pi/agent/extensions/nuke-session.ts".source = piExtensions + "/nuke-session.ts";
    home.file.".pi/agent/ORCHESTRATOR.md".source = ../../../home/config/llm/ORCHESTRATOR.md;
    home.file.".pi/agent/extensions/goal.ts".text = ''
      export { default } from "${piRoot + "/goal"}/index.ts";
    '';
    home.file.".pi/agent/extensions/question.ts".source = "${piExtensions}/question.ts";
    # Validation errors have details = {}, not a todo state snapshot. The pinned
    # example crashes when rendering these errors or restoring their session.
    home.file.".pi/agent/extensions/todo.ts".source = pkgs.runCommand "pi-todo.ts" { } ''
      cp ${pkgs.local.pi}/libexec/pi/examples/extensions/todo.ts "$out"
      chmod u+w "$out"
      substituteInPlace "$out" --replace-fail \
        'if (!details) {' \
        'if (!details || !["list", "add", "toggle", "clear"].includes(details.action)) {' \
        --replace-fail \
        'if (details) {' \
        'if (details && Array.isArray(details.todos) && Number.isInteger(details.nextId)) {'
    '';
    # Subagent delegation auto-discovered by Pi. Agent frontmatter pins model
    # and thinking for each role.
    # Adapted pinned upstream example: interactive herdr teams and persona skills.
    home.file.".pi/agent/extensions/subagent".source = "${piExtensions}/subagent";
    # Pinned upstream fuzzy history overlay. Enter restores without submitting.
    # History/index/settings follow getAgentDir().
    home.file.".pi/agent/extensions/prompt-history".source = promptHistory;
    home.file.".pi/agent/agents/scout.md".source = piRoot + "/agents/scout.md";
    home.file.".pi/agent/agents/planner.md".source = piRoot + "/agents/planner.md";
    home.file.".pi/agent/agents/reviewer.md".source = piRoot + "/agents/reviewer.md";
    home.file.".pi/agent/agents/worker.md".source = piRoot + "/agents/worker.md";
    home.file.".pi/agent/agents/architect.md".source = piRoot + "/agents/architect.md";
    home.file.".pi/agent/agents/builder.md".source = piRoot + "/agents/builder.md";
    home.file.".pi/agent/agents/sceptic.md".source = piRoot + "/agents/sceptic.md";
    home.file.".pi/agent/agents/test-engineer.md".source = piRoot + "/agents/test-engineer.md";
    home.file.".pi/agent/agents/security-reviewer.md".source = piRoot + "/agents/security-reviewer.md";
    home.file.".pi/agent/agents/domain-specialist.md".source = piRoot + "/agents/domain-specialist.md";
    home.file.".pi/agent/agents/interface-designer.md".source =
      piRoot + "/agents/interface-designer.md";
    home.file.".pi/agent/agents/dashboard-designer.md".source =
      piRoot + "/agents/dashboard-designer.md";
    home.file.".pi/agent/agents/communication-designer.md".source =
      piRoot + "/agents/communication-designer.md";
    home.file.".pi/agent/prompts/implement.md".source =
      "${pkgs.local.pi}/libexec/pi/examples/extensions/subagent/prompts/implement.md";
    home.file.".pi/agent/prompts/scout-and-plan.md".source =
      "${pkgs.local.pi}/libexec/pi/examples/extensions/subagent/prompts/scout-and-plan.md";
    home.file.".pi/agent/prompts/implement-and-review.md".source =
      "${pkgs.local.pi}/libexec/pi/examples/extensions/subagent/prompts/implement-and-review.md";
    home.file.".pi/agent/prompts/plan-work.md".source = piRoot + "/prompts/plan-work.md";
    home.file.".pi/agent/prompts/review.md".source = piRoot + "/prompts/review.md";
    home.file.".pi/agent/prompts/design.md".source = piRoot + "/prompts/design.md";

    # Credentials resolve at connection time, never into the Nix store.
    home.file.".config/mcp/mcp.json".text = builtins.toJSON {
      mcpServers = llmMcps.piServers // config.coding.pi.extraMcpServers;
      settings = {
        hostConfigDiscovery = "off";
        directTools = false;
        namespaceProxyTools = false;
        scriptMode = false;
        idleTimeout = 10;
        mcpFooterStatus = "compact";
      };
    };

    # Fill missing keys in writable defaults; keep existing user settings.
    home.activation.piSettingsDefaults = lib.hm.dag.entryAfter [ "sops-nix" ] ''
      ${piConfig}/bin/pi-merge-settings \
        ${piRoot + "/settings-defaults.json"} \
        "$HOME/.pi/agent/settings.json"
      ${piConfig}/bin/pi-merge-settings \
        ${piRoot + "/keybindings-defaults.json"} \
        "$HOME/.pi/agent/keybindings.json"
    '';
  };
}
