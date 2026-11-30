{
  config,
  lib,
  pkgs,
  ...
}:
let
  piModels = builtins.fromJSON (builtins.readFile ../../../home/config/pi/models.json);
  localProvider =
    id: name: envName:
    let
      provider = piModels.providers.${id};
    in
    {
      package = "@opencode/ai/providers/openai-compatible";
      inherit name;
      settings = {
        baseURL =
          if config.machine.localModelProvider == id then "http://127.0.0.1:8081/v1" else provider.baseUrl;
        apiKey = "{env:${envName}}";
      };
      models = builtins.listToAttrs (
        map (model: {
          name = model.id;
          value = {
            inherit (model) name;
            capabilities.tools = true;
            limit = {
              context = model.contextWindow;
              output = model.maxTokens;
            };
          };
        }) provider.models
      );
    };
  sopsExport = name: ''
    if [ -z "''${${name}+x}" ]; then
      if ${name}="$(${pkgs.local.read-sops-secret}/bin/read-sops-secret ${
        lib.escapeShellArg config.sops.secrets.${name}.path
      } 2>/dev/null)"; then
        export ${name}
      else
        unset ${name}
      fi
    fi
  '';
in
{
  coding.opencode.wrapperInit = ''
    export PI_AGENT_BUS_URL="''${PI_AGENT_BUS_URL-http://terminus:7420}"
    export PI_AGENT_BUS_CONTROL="''${PI_AGENT_BUS_CONTROL-1}"
    export PI_AGENT_BUS_OPERATOR_NOTICES="''${PI_AGENT_BUS_OPERATOR_NOTICES-1}"
    export PI_AGENT_BUS_OPERATOR_READ="''${PI_AGENT_BUS_OPERATOR_READ-1}"
    export PI_AGENT_BUS_OPERATOR_HISTORY="''${PI_AGENT_BUS_OPERATOR_HISTORY-1}"
    export PI_AGENT_BUS_AUTO_LABEL="''${PI_AGENT_BUS_AUTO_LABEL-0}"
    ${sopsExport "PI_AGENT_BUS_TOKEN"}
    ${sopsExport "OPENCODE_GO_KEY"}
    ${sopsExport "ELEVENLABS_API_KEY"}
    ${sopsExport "LOCAL_LLM_RELAY_API_KEY"}
    ${sopsExport "LOCAL_LLM_ANDROMEDA_API_KEY"}
  '';

  coding.opencode.extraProviders = {
    "opencode-go".settings.apiKey = "{env:OPENCODE_GO_KEY}";
    relay = lib.recursiveUpdate (localProvider "relay" "Relay" "LOCAL_LLM_RELAY_API_KEY") {
      settings.reasoningEffort = "medium";
    };
    andromeda = localProvider "andromeda" "Andromeda" "LOCAL_LLM_ANDROMEDA_API_KEY";
  };
}
