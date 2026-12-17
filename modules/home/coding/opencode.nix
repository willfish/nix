{
  config,
  lib,
  pkgs,
  ...
}:
let
  llmMcps = import ./mcp-catalogue.nix { inherit config pkgs; };
  adapt = lib.getExe pkgs.buildPackages.local.opencode-adapt;
  configRoot = ../../../home/config;
  mcpCommand = name: "${config.home.homeDirectory}/.local/bin/${name}";
  mcpServers = builtins.listToAttrs (
    map (server: {
      inherit (server) name;
      value =
        if server ? url then
          {
            type = "remote";
            description = server.description or server.name;
            inherit (server) url;
            codemode = true;
            lazy = true;
            oauth = false;
            timeout.execution = (server.toolTimeout or 120) * 1000;
          }
        else
          {
            type = "local";
            description = server.description or server.name;
            command = [ (mcpCommand server.wrapper) ];
            codemode = true;
            lazy = true;
            timeout.execution = (server.toolTimeout or 120) * 1000;
          };
    }) llmMcps.servers
  );
  agentNames = map (name: lib.removeSuffix ".md" name) (
    builtins.attrNames (
      lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".md" name) (
        builtins.readDir (configRoot + "/pi/agents")
      )
    )
  );
  agentField =
    name: field:
    let
      line = lib.findFirst (lib.hasPrefix "${field}: ") "" (
        lib.splitString "\n" (builtins.readFile (configRoot + "/pi/agents/${name}.md"))
      );
    in
    lib.removePrefix "${field}: " line;
  agentModel =
    name:
    let
      model =
        lib.replaceStrings
          [
            "openai-codex/"
            "google-ai-ultra/"
            "github-copilot/claude-opus-5.5"
          ]
          [
            "openai/"
            "google-ai-plan/"
            "claude-agent/opus"
          ]
          (agentField name "model");
      thinking = agentField name "thinking";
    in
    model + lib.optionalString (thinking != "" && thinking != "off") "#${thinking}";
  agentSkills = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = lib.filter (skill: skill != "") (
        map lib.trim (
          lib.splitString "," (lib.removeSuffix "]" (lib.removePrefix "[" (agentField name "skills")))
        )
      );
    }) agentNames
  );
  agents = pkgs.runCommand "opencode-v2-agents" { } ''
    mkdir -p "$out"
    ${adapt} --kind agent ${configRoot + "/pi/agents"} "$out"
    ${lib.concatMapStringsSep "\n" (name: ''
      ${lib.optionalString (agentField name "model" != "") ''
        substituteInPlace "$out/${name}.md" --replace-fail \
          ${lib.escapeShellArg "model: ${agentField name "model"}"} \
          ${lib.escapeShellArg "model: ${agentModel name}"}
      ''}
      ${lib.optionalString (agentSkills.${name} != [ ]) ''
        substituteInPlace "$out/${name}.md" --replace-fail \
          ${lib.escapeShellArg "Load these skills when the task reaches their trigger: ${lib.concatStringsSep ", " agentSkills.${name}}.\n"} \
          ""
      ''}
    '') agentNames}
    for file in "$out/"*.md; do
      substituteInPlace "$file" \
        --replace-quiet 'ask_coordinator' 'the native question tool' \
        --replace-quiet ', with requiresUser.' ', using the native question tool for human decisions.'
    done
  '';
  commands = pkgs.runCommand "opencode-commands" { } ''
    mkdir -p "$out"
    ${adapt} --kind command ${configRoot + "/pi/prompts"} "$out"
    # Use OpenCode's built-in review command.
    rm "$out/review.md"
    cp ${configRoot + "/opencode/commands"}/*.md "$out/"
    substituteInPlace "$out/plan-work.md" --replace-fail \
      'Use the todo tool for' 'Use the native todowrite tool for'
  '';
  orchestratorRules = lib.concatMapStringsSep "\n" (section: "## ${lib.trim section}\n") (
    lib.filter (lib.hasPrefix "Design routing\n") (
      lib.splitString "## " (builtins.readFile (configRoot + "/llm/ORCHESTRATOR.md"))
    )
  );
  busEnabled = (config.programs.pi-agent-bus or { }).enable or false;
  busClient =
    pkgs.runCommand "opencode-bus-client"
      {
        src = config.programs.pi-agent-bus.package;
      }
      ''
        mkdir -p "$out/extension" "$out/node_modules/@earendil-works/pi-tui"
        cp -a "$src/extension/." "$out/extension/"
        cp ${configRoot + "/opencode/pi-tui-stub.js"} "$out/node_modules/@earendil-works/pi-tui/index.js"
        printf '%s\n' '{"name":"@earendil-works/pi-tui","type":"module","main":"index.js"}' \
          > "$out/node_modules/@earendil-works/pi-tui/package.json"
      '';
  busPlugin = lib.replaceStrings [ "@BUS_CLIENT@" ] [ "${busClient}" ] (
    builtins.readFile (configRoot + "/opencode/agent-bus.ts")
  );
  harness = pkgs.runCommand "opencode-workflow" { } ''
    mkdir -p "$out"
    cp -r ${configRoot + "/opencode/harness"}/. "$out/"
    cp ${configRoot + "/pi/extensions/skill-catalog/catalog.ts"} "$out/skill-search.ts"
    cp ${
      if busEnabled then
        pkgs.writeText "bus-source.ts" busPlugin
      else
        pkgs.writeText "bus-source.ts" "export default async function () { return null; }"
    } "$out/bus-source.ts"
    cp ${pkgs.writeText "role-skills.json" (builtins.toJSON agentSkills)} "$out/role-skills.json"
  '';
in
{
  options.coding.opencode = {
    defaultModel = lib.mkOption {
      type = lib.types.str;
      default = "google-ai-plan/gemini-4-neon";
      description = "Default OpenCode model in provider/model format.";
    };
    wrapperInit = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Shell initialization run before the OpenCode wrapper starts OpenCode.";
    };
    extraProviders = lib.mkOption {
      type = lib.types.attrsOf lib.types.attrs;
      default = { };
      description = "Additional model providers for OpenCode.";
    };
    extraPlugins = lib.mkOption {
      type = lib.types.listOf lib.types.attrs;
      default = [ ];
      description = "Additional OpenCode plugin entries.";
    };
  };

  config = {
    home.packages = [ pkgs.local.opencode ];

    home.file = {
      ".local/bin/opencode" = {
        executable = true;
        text = ''
          #!${pkgs.bash}/bin/bash
          set -euo pipefail

          ${config.coding.opencode.wrapperInit}

          exec ${pkgs.local.opencode}/bin/opencode2 "$@"
        '';
      };
      ".config/opencode/cli.json".text = builtins.toJSON {
        "$schema" = "https://opencode.ai/v2/cli.json";
        session.sidebar = "hide";
        tabs.mode = "off";
        keybinds = {
          "app.clear" = "none";
          "model.list" = "ctrl+l,<leader>m";
          "prompt.editor" = "ctrl+g,<leader>e";
          "session.first" = "home";
        };
      };
      ".config/opencode/opencode.json".text = builtins.toJSON {
        "$schema" = "https://opencode.ai/config.json";
        model = config.coding.opencode.defaultModel;
        mcp.servers = mcpServers;
        autoupdate = false;
        experimental.todo = true;
        permissions = [
          {
            action = "*";
            resource = "*";
            effect = "allow";
          }
        ];
        plugins = [
          {
            package = "${harness}";
            options.busEnabled = busEnabled;
          }
        ]
        ++ config.coding.opencode.extraPlugins;
        agents = builtins.listToAttrs (
          map (name: {
            inherit name;
            value.permissions = [
              {
                action = "subagent";
                resource = "*";
                effect = "deny";
              }
            ]
            ++
              lib.optional (agentField name "tools" != "" && !(lib.hasInfix "edit" (agentField name "tools")))
                {
                  action = "edit";
                  resource = "*";
                  effect = "deny";
                };
          }) agentNames
        );
        providers = {
          openai.settings.reasoningEffort = "medium";
        }
        // config.coding.opencode.extraProviders;
      };
      ".config/opencode/agents".source = agents;
      ".config/opencode/commands".source = commands;
      ".config/opencode/ORCHESTRATOR.md".text = orchestratorRules;
    };
  };
}
