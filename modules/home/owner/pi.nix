{
  config,
  lib,
  pkgs,
  ...
}:
let
  readSopsSecret = pkgs.local.read-sops-secret;
  sopsApiKey =
    name:
    "!${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.${name}.path}";
  busEnabled = (config.programs.pi-agent-bus or { }).enable or false;
  localProvider = config.machine.localModelProvider;
in
{
  coding.pi.wrapperInit = ''
    export PI_AGENT_BUS_URL="''${PI_AGENT_BUS_URL-http://terminus:7420}"
    export PI_AGENT_BUS_CONTROL="''${PI_AGENT_BUS_CONTROL-1}"
    export PI_AGENT_BUS_OPERATOR_NOTICES="''${PI_AGENT_BUS_OPERATOR_NOTICES-1}"
    export PI_AGENT_BUS_OPERATOR_READ="''${PI_AGENT_BUS_OPERATOR_READ-1}"
    export PI_AGENT_BUS_OPERATOR_HISTORY="''${PI_AGENT_BUS_OPERATOR_HISTORY-1}"
    bus_enabled=${if busEnabled then "1" else "0"}
    bus_offline="''${PI_OFFLINE:-}"
    if [[ "''${bus_offline,,}" =~ ^[[:space:]]*(1|true|yes)[[:space:]]*$ ]]; then
      bus_enabled=0
    fi
    for arg in "$@"; do
      case "$arg" in --offline) bus_enabled=0 ;; esac
    done
    if [ "$bus_enabled" = "1" ] && [ "''${PI_AGENT_BUS_ENABLED:-}" != "0" ] \
      && [ -z "''${PI_AGENT_BUS_TOKEN+x}" ]; then
      # A missing/unavailable secret must not abort Pi under strict shell mode.
      if PI_AGENT_BUS_TOKEN="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.PI_AGENT_BUS_TOKEN.path} 2>/dev/null)"; then
        export PI_AGENT_BUS_TOKEN
      else
        unset PI_AGENT_BUS_TOKEN
      fi
    fi
    unset bus_enabled bus_offline

    if [ -z "''${TYPESAFE_API_KEY+x}" ]; then
      if TYPESAFE_API_KEY="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.TYPESAFE_API_KEY.path} 2>/dev/null)"; then
        export TYPESAFE_API_KEY
      else
        unset TYPESAFE_API_KEY
      fi
    fi
  '';

  # Credentials resolve at connection time, never into the Nix store.
  coding.pi.extraMcpServers.huggingface = {
    url = "https://huggingface.co/mcp";
    auth = "bearer";
    bearerToken = sopsApiKey "HF_TOKEN";
    lifecycle = "lazy";
    directTools = false;
    protocolVersion = "legacy";
    requestTimeoutMs = 120000;
    description = "Search Hugging Face models, datasets, papers and documentation, and use Spaces tools.";
  };

  # Built-in catalogs stay intact. OpenCode Zen's Astra entry looks like
  # ChatGPT subscription Astra and 401s with this account.
  home.file.".pi/agent/models.json".source =
    pkgs.runCommand "pi-models.json" { src = ../../../home/config/pi/models.json; }
      ''
        ${pkgs.jq}/bin/jq \
          --arg go ${lib.escapeShellArg (sopsApiKey "OPENCODE_GO_KEY")} \
          --arg relay ${lib.escapeShellArg (sopsApiKey "LOCAL_LLM_RELAY_API_KEY")} \
          --arg andromeda ${lib.escapeShellArg (sopsApiKey "LOCAL_LLM_ANDROMEDA_API_KEY")} \
          --arg localProvider ${lib.escapeShellArg (if localProvider == null then "" else localProvider)} \
          '.providers["opencode-go"].apiKey = $go
           | .providers.relay.apiKey = $relay
           | .providers.andromeda.apiKey = $andromeda
           | if $localProvider == "" then .
             else .providers[$localProvider].baseUrl = "http://127.0.0.1:8081/v1" end' \
          "$src" > "$out"
      '';

  home.activation.piAuth = lib.hm.dag.entryAfter [ "piSettingsDefaults" ] ''
    ${pkgs.local.pi-config}/bin/pi-merge-auth \
      "$HOME/.pi/agent/auth.json" \
      --drop openai \
      --drop opencode \
      --oauth-provider openai-codex \
      --refresh-file ${lib.escapeShellArg config.sops.secrets.PI_OPENAI_CODEX_REFRESH.path} \
      --account-file ${lib.escapeShellArg config.sops.secrets.PI_OPENAI_CODEX_ACCOUNT_ID.path}
  '';
}
