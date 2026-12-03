{
  config,
  lib,
  pkgs,
  ...
}:
let
  readSopsSecret = pkgs.local.read-sops-secret;
  awsAccessPortal = pkgs.local.aws-access-portal;
  slackSession = pkgs.local.slack-session;
  inherit (import ../coding/mcp-catalogue.nix { inherit config pkgs; }) servers;
  enabled = name: builtins.any (server: server.name == name) servers;
  slackMcpServer = pkgs.local.slack-mcp-server;
  braveSearchMcpServer = pkgs.local.brave-search-mcp-server;
  telegramMcpServer = pkgs.local.telegram-mcp;
  telegramLogin = pkgs.local.telegram-login;
  inherit (config) features;
  arxivMode = config.nas.arxiv.mode or "off";
  booksMode = config.nas.books.mode or "off";
  packages = {
    github = pkgs.github-mcp-server;
    arxiv = pkgs.openssh;
    "web-search" = braveSearchMcpServer;
    "tor-mcp" = pkgs.local.tor-mcp;
    terraform = pkgs.terraform-mcp-server;
    slack = slackMcpServer;
    telegram = telegramMcpServer;
    gmail = pkgs.local.himalaya-mcp;
    outlook = pkgs.local.outlook-mcp;
    newrelic = pkgs.local.newrelic-mcp;
  };
in
{
  coding.mcp.additionalServers = [
    {
      name = "jira";
      description = "Issues, projects and workflows";
      enabled = features.work;
      wrapper = "mcp-jira";
    }
    {
      name = "github";
      description = "Repositories, code, issues and pull requests";
      wrapper = "mcp-github";
    }
    {
      name = "arxiv";
      description = "Search and read research papers";
      enabled = arxivMode != "off";
      wrapper = "mcp-arxiv";
    }
    {
      name = "books";
      description = "Search and read the offline book and reference library on Terminus";
      enabled = booksMode != "off";
      wrapper = "mcp-books";
    }
    {
      name = "books-local";
      description = "Search and read the portable offline essentials copy without network access";
      enabled = booksMode != "off" && features.desktop && pkgs.stdenv.isLinux;
      wrapper = "mcp-books-local";
    }
    {
      name = "web-search";
      description = "Search the public web";
      wrapper = "mcp-web-search";
    }
    {
      name = "tor-mcp";
      description = "Tor browser sessions and onion research";
      enabled =
        config.machine.name == "andromeda"
        && features.desktop
        && pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      wrapper = "mcp-tor";
      toolTimeout = 360;
    }
    {
      name = "terraform";
      description = "Terraform provider and module registries";
      enabled = features.work;
      wrapper = "mcp-terraform";
    }
    {
      name = "slack";
      description = "Slack messages and people";
      enabled = features.work;
      wrapper = "mcp-slack";
    }
    {
      name = "telegram";
      description = "Telegram messages";
      enabled = features.telegram;
      wrapper = "mcp-telegram";
    }
    {
      name = "gmail";
      description = "Personal email";
      enabled = features.email;
      wrapper = "mcp-himalaya";
    }
    {
      name = "outlook";
      description = "Work email";
      enabled = features.work && features.visibleBrowser;
      wrapper = "mcp-outlook";
      toolTimeout = 360;
    }
    {
      name = "newrelic";
      description = "Read-only observability and alerts";
      enabled = features.work;
      wrapper = "mcp-newrelic";
    }
    {
      name = "aws-access-portal";
      description = "AWS access portal status and authorized credentials";
      enabled = features.work;
      wrapper = "mcp-aws-access-portal";
      toolTimeout = 180;
    }
  ]
  ++ config.privateConfig.mcpServers;

  home.packages = map (server: packages.${server.name}) (
    builtins.filter (server: builtins.hasAttr server.name packages) servers
  );

  home.file.".local/bin/mcp-web-search" = lib.mkIf (enabled "web-search") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      # The official server reads this file itself. Do not copy the key into the environment.
      key_file=${lib.escapeShellArg config.sops.secrets.BRAVE_API_KEY.path}
      if [ ! -s "$key_file" ]; then
        echo "BRAVE_API_KEY is missing from sops-nix secrets" >&2
        exit 1
      fi
      exec ${braveSearchMcpServer}/bin/brave-search-mcp-server \
        --transport stdio \
        --logging-level error \
        --brave-api-key-file "$key_file" \
        --enabled-tools brave_web_search brave_llm_context
    '';
  };

  home.file.".local/bin/mcp-github" = lib.mkIf (enabled "github") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      GITHUB_PERSONAL_ACCESS_TOKEN="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.GITHUB_CLASSIC_PERSONAL_ACCESS_TOKEN.path})"
      : "''${GITHUB_PERSONAL_ACCESS_TOKEN:?GITHUB_CLASSIC_PERSONAL_ACCESS_TOKEN must be set in sops-nix secrets}"
      export GITHUB_PERSONAL_ACCESS_TOKEN

      exec ${pkgs.github-mcp-server}/bin/github-mcp-server \
        --toolsets=default,actions,notifications,code_security,secret_protection,dependabot \
        stdio
    '';
  };

  home.file.".local/bin/mcp-tor" = lib.mkIf (enabled "tor-mcp") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail
      exec ${pkgs.local.tor-mcp}/bin/tor-mcp mcp
    '';
  };

  home.file.".local/bin/mcp-terraform" = lib.mkIf (enabled "terraform") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      exec ${pkgs.terraform-mcp-server}/bin/terraform-mcp-server stdio
    '';
  };

  home.file.".local/bin/mcp-aws-access-portal" = lib.mkIf (enabled "aws-access-portal") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      # Tool arguments and the parent environment cannot approve production admin.
      unset AWS_PORTAL_APPROVAL_COMMAND AWS_PORTAL_ALLOW_APPROVAL_HOOK

      export PATH=${lib.escapeShellArg "${pkgs.fuzzel}/bin"}:"$PATH"
      exec ${awsAccessPortal}/bin/aws-access-portal
    '';
  };

  home.file.".local/bin/mcp-outlook" = lib.mkIf (enabled "outlook") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail
      exec ${pkgs.local.outlook-mcp}/bin/outlook-mcp "$@"
    '';
  };

  home.file.".local/bin/mcp-newrelic" = lib.mkIf (enabled "newrelic") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      unset NEW_RELIC_API_KEY NEW_RELIC_ACCOUNT_ID NEW_RELIC_REGION
      export NEW_RELIC_API_KEY_FILE=${lib.escapeShellArg config.sops.secrets.NEW_RELIC_API_KEY.path}
      export NEW_RELIC_ACCOUNT_ID_FILE=${lib.escapeShellArg config.sops.secrets.NEW_RELIC_ACCOUNT_ID.path}
      export NEW_RELIC_REGION_FILE=${lib.escapeShellArg config.sops.secrets.NEW_RELIC_REGION.path}
      export NEW_RELIC_READ_ONLY=1
      exec ${pkgs.local.newrelic-mcp}/bin/newrelic-mcp-c "$@"
    '';
  };

  home.file.".local/bin/mcp-himalaya" = lib.mkIf (enabled "gmail") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      export HIMALAYA_BINARY=${pkgs.himalaya}/bin/himalaya
      exec ${pkgs.local.himalaya-mcp}/bin/himalaya-mcp
    '';
  };

  home.file.".local/bin/mcp-slack" = lib.mkIf (enabled "slack") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      # Canonical Slack auth: browser session tokens in sops
      # (SLACK_XOXC + SLACK_COOKIE_D). Optional local refresh file can
      # override when tokens have just been re-extracted via CDP.
      session_env="''${XDG_CONFIG_HOME:-$HOME/.config}/slack-session/tokens.env"
      if [ -r "$session_env" ]; then
        # Read legacy raw assignments as data, never evaluate shell text.
        while IFS='=' read -r key value || [ -n "$key" ]; do
          case "$key" in
            SLACK_XOXC)
              if [[ "$value" =~ ^xoxc-[A-Za-z0-9%._-]+$ ]]; then SLACK_XOXC="$value"; fi
              ;;
            SLACK_COOKIE_D)
              if [[ "$value" =~ ^xoxd-[A-Za-z0-9%._/+=-]+$ ]]; then SLACK_COOKIE_D="$value"; fi
              ;;
            SLACK_TEAM_ID)
              if [[ "$value" =~ ^[A-Za-z0-9_-]+$ ]]; then SLACK_TEAM_ID="$value"; fi
              ;;
          esac
        done < "$session_env"
        :
      fi

      if [ -z "''${SLACK_XOXC:-}" ]; then
        SLACK_XOXC="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.SLACK_XOXC.path})"
      fi
      if [ -z "''${SLACK_COOKIE_D:-}" ]; then
        SLACK_COOKIE_D="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.SLACK_COOKIE_D.path})"
      fi
      if [ -z "''${SLACK_TEAM_ID:-}" ]; then
        SLACK_TEAM_ID="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.SLACK_TEAM_ID.path})"
      fi

      : "''${SLACK_XOXC:?SLACK_XOXC must be set (sops or slack-session/tokens.env)}"
      : "''${SLACK_COOKIE_D:?SLACK_COOKIE_D must be set (sops or slack-session/tokens.env)}"
      : "''${SLACK_TEAM_ID:?SLACK_TEAM_ID must be set}"

      # The native server prioritizes OAuth tokens over browser credentials.
      unset SLACK_MCP_XOXP_TOKEN SLACK_MCP_XOXB_TOKEN
      export SLACK_MCP_XOXC_TOKEN="$SLACK_XOXC"
      export SLACK_MCP_XOXD_TOKEN="$SLACK_COOKIE_D"
      export SLACK_MCP_ADD_MESSAGE_TOOL=true
      export SLACK_MCP_REACTION_TOOL=true

      # Preserve existing read/write tools and add search. Credentials stay in
      # the environment; the native server manages its own workspace caches.
      exec ${slackMcpServer}/bin/slack-mcp-server \
        --transport stdio \
        --enabled-tools conversations_history,conversations_replies,conversations_add_message,reactions_add,conversations_search_messages,channels_list,users_search
    '';
  };

  home.file.".local/bin/slack-refresh-session" = lib.mkIf (enabled "slack") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail
      export OUT_FILE="''${XDG_CONFIG_HOME:-$HOME/.config}/slack-session/tokens.env"
      export SLACK_CDP_URL="''${SLACK_CDP_URL:-http://127.0.0.1:9222}"
      # Target the workspace the MCP uses, not whichever Slack tab is open.
      if [ -z "''${SLACK_TEAM_ID:-}" ]; then
        SLACK_TEAM_ID="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.SLACK_TEAM_ID.path})"
      fi
      export SLACK_TEAM_ID
      exec ${slackSession}/bin/slack-refresh-session "$@"
    '';
  };

  home.file.".local/bin/mcp-telegram" = lib.mkIf (enabled "telegram") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      TELEGRAM_API_ID="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.TELEGRAM_API_ID.path})"
      TELEGRAM_API_HASH="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.TELEGRAM_API_HASH.path})"

      : "''${TELEGRAM_API_ID:?TELEGRAM_API_ID must be set in sops-nix secrets}"
      : "''${TELEGRAM_API_HASH:?TELEGRAM_API_HASH must be set in sops-nix secrets}"
      export TELEGRAM_API_ID TELEGRAM_API_HASH

      # File-based Telethon session (the session file is full account
      # access): private local state, never in the repo or the Nix store.
      state_root="''${XDG_STATE_HOME:-$HOME/.local/state}"
      state_dir="$state_root/telegram-mcp"
      install -d -m 0700 "$state_dir"
      export XDG_STATE_HOME="$state_root"
      export TELEGRAM_SESSION_NAME="$state_dir/session"
      # Upstream defaults this to CWD-relative data/transcripts; pin it.
      export TELEGRAM_TRANSCRIPT_CACHE_DIR="$state_dir/transcripts"
      export TELEGRAM_LOG_FILE="$state_dir/mcp_errors.log"

      # Use these file roots when the client cannot supply usable MCP Roots.
      export TELEGRAM_ALLOW_SERVER_ROOTS_FALLBACK=true
      exec ${telegramMcpServer}/bin/telegram-mcp "$state_dir" /tmp "$HOME"
    '';
  };

  home.file.".local/bin/telegram-mcp-login" = lib.mkIf (enabled "telegram") {
    executable = true;
    text = ''
      #!${pkgs.bash}/bin/bash
      set -euo pipefail

      TELEGRAM_API_ID="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.TELEGRAM_API_ID.path})"
      TELEGRAM_API_HASH="$(${readSopsSecret}/bin/read-sops-secret ${lib.escapeShellArg config.sops.secrets.TELEGRAM_API_HASH.path})"

      : "''${TELEGRAM_API_ID:?TELEGRAM_API_ID must be set in sops-nix secrets}"
      : "''${TELEGRAM_API_HASH:?TELEGRAM_API_HASH must be set in sops-nix secrets}"
      export TELEGRAM_API_ID TELEGRAM_API_HASH

      state_root="''${XDG_STATE_HOME:-$HOME/.local/state}"
      state_dir="$state_root/telegram-mcp"
      install -d -m 0700 "$state_dir"
      export XDG_STATE_HOME="$state_root"
      export TELEGRAM_SESSION_NAME="$state_dir/session"

      exec ${telegramLogin}/bin/telegram-mcp-login
    '';
  };

  home.activation.configureGithubCliAuth = lib.hm.dag.entryAfter [ "sops-nix" ] ''
    github_token_file=${lib.escapeShellArg config.sops.secrets.GITHUB_CLASSIC_PERSONAL_ACCESS_TOKEN.path}
    if [ -r "$github_token_file" ]; then
      github_token="$(${readSopsSecret}/bin/read-sops-secret "$github_token_file")"
      current_token="$(${pkgs.coreutils}/bin/env -u GH_TOKEN -u GITHUB_TOKEN GH_PROMPT_DISABLED=1 ${pkgs.coreutils}/bin/timeout 5s ${pkgs.gh}/bin/gh auth token --hostname github.com 2>/dev/null || true)"
      if [ "$current_token" != "$github_token" ]; then
        if ! printf '%s' "$github_token" | ${pkgs.coreutils}/bin/env -u GH_TOKEN -u GITHUB_TOKEN GH_PROMPT_DISABLED=1 ${pkgs.coreutils}/bin/timeout 15s ${pkgs.gh}/bin/gh auth login --hostname github.com --with-token >/dev/null; then
          echo "warning: failed to configure GitHub CLI auth from sops secret" >&2
        fi
      fi
    fi
  '';
}
