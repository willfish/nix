{
  config,
  lib,
  pkgs,
  ...
}:
let
  graphicalSessionPath = lib.concatStringsSep ":" [
    "${config.home.homeDirectory}/.local/bin"
    "${config.home.homeDirectory}/.bin"
    "${config.home.homeDirectory}/go/bin"
    "${config.home.profileDirectory}/bin"
    "/etc/profiles/per-user/${config.home.username}/bin"
    "/nix/var/nix/profiles/default/bin"
    "/run/current-system/sw/bin"
  ];
in
{
  # Share NixOS's compact locale archive instead of Home Manager's full ~222 MiB default.
  i18n.glibcLocales = lib.mkIf pkgs.stdenv.isLinux (
    pkgs.glibcLocales.override {
      allLocales = false;
      locales = [
        "C.UTF-8/UTF-8"
        "en_US.UTF-8/UTF-8"
        "en_GB.UTF-8/UTF-8"
      ];
    }
  );

  home.sessionVariables = {
    EDITOR = "nvim";
    GIT_PAGER = "delta";
    LESS = "-R";
    MANPAGER = "nvim +Man!";
    MUX_BACKEND = if config.features.desktop then "herdr-app" else "herdr";
    NH_HOME_FLAKE = config.dotfiles.sourceDirectory;
    NH_OS_FLAKE = config.dotfiles.sourceDirectory;
    NIXPKGS_ALLOW_UNFREE = 1;
    PAGER = "less --raw-control-chars -F -X";
    # Host bat/delta syntax theme; fish swaps the mode suffix at startup.
    BAT_THEME = "host-dark";
    RUBYOPT = "--enable-yjit";
    VISUAL = "nvim";
    fish_greeting = "";
  }
  // lib.optionalAttrs config.features.desktop {
    BROWSER = "brave";
    DEFAULT_BROWSER = "brave";
    TERMINAL = "ghostty";
  };

  home.sessionPath = [
    "$HOME/.bin"
    "$HOME/go/bin"
  ];

  systemd.user.sessionVariables = lib.mkIf config.features.desktop {
    PATH = graphicalSessionPath;
    SHELL = "${pkgs.fish}/bin/fish";
    # Launcher-started Qt apps inherit the user manager, not Hyprland's env.
    QT_QPA_PLATFORMTHEME = "gtk3";
  };

  home.activation.importGraphicalSessionEnvironment = lib.mkIf config.features.desktop (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      systemdStatus=$(${pkgs.systemd}/bin/systemctl --user is-system-running 2>&1 || true)

      if [[ $systemdStatus == 'running' || $systemdStatus == 'degraded' ]]; then
        ${pkgs.systemd}/bin/systemctl --user set-environment \
          PATH=${lib.escapeShellArg graphicalSessionPath} \
          SHELL=${pkgs.fish}/bin/fish \
          QT_QPA_PLATFORMTHEME=gtk3

        env \
          PATH=${lib.escapeShellArg graphicalSessionPath} \
          SHELL=${pkgs.fish}/bin/fish \
          QT_QPA_PLATFORMTHEME=gtk3 \
          ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd PATH SHELL QT_QPA_PLATFORMTHEME

        if command -v hyprctl >/dev/null 2>&1 && [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
          hyprctl keyword env QT_QPA_PLATFORMTHEME,gtk3 || true
        fi
        # Walker keeps the environment it was started with. Restart it so
        # launcher-started Qt apps pick up the platform theme without a relogin.
        ${pkgs.systemd}/bin/systemctl --user try-restart walker.service || true
      else
        echo "Skipping graphical session env import: user systemd not running ($systemdStatus)."
      fi

      unset systemdStatus
    ''
  );
}
