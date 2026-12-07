{
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (pkgs) stdenv;
  aliases = {
    a = "herdr";
    ag = "rg";
    c = "opencode";
    cat = "bat";
    co = "opencode";
    code = "opencode";
    la = "lsd -la";
    ll = "lsd -l";
    p = "pi";
    v = "nvim";
    vi = "nvim";
    vim = "nvim";
    vimdiff = "nvim -d";
  }
  // lib.optionalAttrs (stdenv.isLinux && config.features.desktop) {
    agy = "agy --dangerously-skip-permissions";
  };
  abbreviations = {
    a = "herdr";
    ag = "rg";

    cdn = "cd ~/Notes";
    cdr = "cd ~/Repositories";
  }
  // lib.optionalAttrs config.features.development {
    bundle = "bundle install";
    rc = "bundle exec rails console";
    rr = "bundle exec rails routes --expanded";
    rs = "bundle exec rails server";
    sk = "bundle exec sidekiq";
    t = "bundle exec rspec --format p";

  }
  // lib.optionalAttrs config.features.work {
    tg = "terragrunt";
  }
  // lib.optionalAttrs (stdenv.isLinux && config.features.desktop) {
    pbcopy = "wl-copy";
    pbpaste = "wl-paste";
  };
  git-cm = pkgs.writeShellScriptBin "git-cm" ''
    set -euo pipefail

    if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != --default-branch ]; }; then
      echo "usage: git cm [--default-branch]" >&2
      exit 2
    fi

    default_ref="$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [[ "$default_ref" != refs/remotes/origin/* ]] || ! git show-ref --verify --quiet "$default_ref"; then
      # Recreated repositories may lack origin/HEAD. Ask origin rather than
      # guessing main/master, and keep resolver stdout usable by Fish.
      git fetch origin >&2
      git remote set-head origin --auto >&2
      default_ref="$(git symbolic-ref refs/remotes/origin/HEAD)"
    fi
    if [[ "$default_ref" != refs/remotes/origin/* ]] || ! git show-ref --verify --quiet "$default_ref"; then
      echo "git-cm: origin default branch is unknown or missing; no checkout performed" >&2
      exit 1
    fi
    default="''${default_ref#refs/remotes/origin/}"
    if [ "''${1:-}" = --default-branch ]; then
      printf '%s\n' "$default"
      exit 0
    fi

    git switch "$default"
    git-cleanup
  '';
in
{
  home.packages = [
    pkgs.local.git-cleanup
    git-cm
    pkgs.local.wtclean
    pkgs.local.repo-tools
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.nix-index.enable = config.features.desktop;
  programs.nix-index.enableFishIntegration = config.features.desktop;
  programs.nix-index-database.comma.enable = config.features.desktop;

  # Disable man-db cache generation during activation. The openssl package
  # ships ~6200 man3 pages (including a cluster of OSSL_CMP_* ones that
  # mandb 2.13.1 frequently fails to index). This produces noisy but harmless
  # "failed to store entry" warnings in the man-cache step of `nh home switch`.
  # Direct `man` still works; we just skip the (slow, spammy) whatis indexing.
  programs.man.generateCaches = false;

  programs.bash = {
    enable = true;
    shellAliases = aliases;
    initExtra = ''
      __storage_costs_after_nh_switch() {
        local script=${lib.escapeShellArg "${config.dotfiles.sourceDirectory}/scripts/nix-storage-costs"}
        if [ ! -x "$script" ]; then
          printf '\nStorage-cost callback skipped: %s is not executable\n' "$script" >&2
          return 0
        fi

        "$script" --after-nh-switch "$@"
      }

      nh() {
        command nh "$@"
        local nh_status=$?

        if [ "$nh_status" -eq 0 ] && [ "$#" -ge 2 ]; then
          case "$1 $2" in
            "os switch"|"home switch")
              __storage_costs_after_nh_switch "$@" || echo "Storage-cost report failed" >&2
              ;;
          esac
        fi

        return "$nh_status"
      }
    '';
  };

  programs.fish = {
    package = pkgs.fish;
    enable = true;
    shellAliases = aliases;
    shellAbbrs = abbreviations;

    interactiveShellInit =
      (
        if stdenv.isDarwin then
          ''
            # Source Nix daemon environment for fish on macOS (sets PATH, NIX_SSL_CERT_FILE, etc.)
            if test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
              source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
            end

            # Ensure ~/.local/bin is in PATH
            if not contains "$HOME/.local/bin" $PATH
              set -gx PATH "$HOME/.local/bin" $PATH
            end
          ''
        else
          ''
            # Ensure ~/.local/bin is in PATH
            if not contains "$HOME/.local/bin" $PATH
              set -gx PATH "$HOME/.local/bin" $PATH
            end
          ''
      )
      + ''
        # Delta and bat highlight with a syntax theme generated from the host
        # palette. The theme files come in light and dark variants; pick the
        # suffix from the theme-menu mode authority when it exists.
        set -l host_mode dark
        if test -f "$HOME/.local/state/theme-menu/mode"
          set -l menu_mode (string trim < "$HOME/.local/state/theme-menu/mode")
          if contains -- "$menu_mode" light dark
            set host_mode "$menu_mode"
          end
        end
        set -gx BAT_THEME "host-$host_mode"
        # Without a + prefix this replaces the config feature list. The
        # matching host-* feature holds navigate and the palette styles.
        set -gx DELTA_FEATURES "line-numbers decorations host-$host_mode"

        set -gx AWS_DEFAULT_REGION eu-west-2
        set -gx AWS_REGION eu-west-2
        set -gx MUX_BACKEND ${lib.escapeShellArg config.home.sessionVariables.MUX_BACKEND}
        set -gx ERL_AFLAGS "-kernel shell_history enabled"
        set -gx SAM_CLI_TELEMETRY 0
        complete -c gitignore -w git-ignore
      '';

    functions = {
      __git_worktree_path_for_branch = ''
        set -l target $argv[1]

        if test -z "$target"
          return 1
        end

        command git worktree list --porcelain | awk -v branch="refs/heads/$target" '
          /^worktree / { worktree = substr($0, 10) }
          /^branch / && $2 == branch { print worktree; exit }
        '
      '';
      git = ''
        # Navigation must happen in Fish, not the git-cm child process, so the
        # caller moves into an existing default-branch worktree before cleanup.
        if test (count $argv) -eq 1; and test "$argv[1]" = cm
          set -l target (command git-cm --default-branch)
          or return $status
          git switch "$target"
          or return $status
          command git-cleanup
          return $status
        end

        if test (count $argv) -eq 2
          set -l subcommand $argv[1]
          set -l target $argv[2]

          if contains -- $subcommand switch checkout
            if command git rev-parse --is-inside-work-tree >/dev/null 2>/dev/null
              if command git show-ref --verify --quiet "refs/heads/$target"
                set -l current_root (command git rev-parse --show-toplevel 2>/dev/null)
                set -l target_worktree (__git_worktree_path_for_branch $target)

                if test -n "$target_worktree"; and test "$target_worktree" != "$current_root"
                  cd "$target_worktree"
                  return $status
                end
              end
            end
          end
        end

        command git $argv
      '';

      __storage_costs_after_nh_switch = ''
        set -l script ${lib.escapeShellArg "${config.dotfiles.sourceDirectory}/scripts/nix-storage-costs"}
        if not test -x "$script"
          echo
          echo "Storage-cost callback skipped: $script is not executable" >&2
          return 0
        end

        "$script" --after-nh-switch $argv
      '';

      nh = ''
        command nh $argv
        set -l nh_status $status

        if test $nh_status -eq 0; and test (count $argv) -ge 2
          switch "$argv[1] $argv[2]"
            case "os switch" "home switch"
              __storage_costs_after_nh_switch $argv
          end
        end

        return $nh_status
      '';

      gitignore = ''
        set -l templates

        for arg in $argv
          for template in (string split , -- "$arg")
            if test -n "$template"
              set -a templates "$template"
            end
          end
        end

        command git-ignore $templates
      '';
      __notes_iso_date =
        if stdenv.isDarwin then
          ''
            switch "$argv[1]"
              case today
                date +"%Y-%m-%d"
              case yesterday
                date -v-1d +"%Y-%m-%d"
              case tomorrow
                date -v+1d +"%Y-%m-%d"
              case '*'
                return 1
            end
          ''
        else
          ''
            switch "$argv[1]"
              case today
                date +"%Y-%m-%d"
              case yesterday
                date -d yesterday +"%Y-%m-%d"
              case tomorrow
                date -d tomorrow +"%Y-%m-%d"
              case '*'
                return 1
            end
          '';
      today = "notes_on (__notes_iso_date today) today.md";
      yesterday = "notes_on (__notes_iso_date yesterday) today.md";
      tomorrow = "notes_on (__notes_iso_date tomorrow) today.md";
    };
  };
  programs.zoxide.enable = true;
  programs.zoxide.enableFishIntegration = true;
  programs.zoxide.package = pkgs.zoxide;
}
