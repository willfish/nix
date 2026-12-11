{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  configDir = ../../../home/config;
  switchboardIcon =
    pkgs.runCommand "switchboard-icon"
      {
        nativeBuildInputs = [ pkgs.librsvg ];
      }
      ''
        mkdir -p "$out"
        rsvg-convert -w 512 -h 512 ${configDir}/switchboard/icon.svg -o "$out/switchboard.png"
      '';
  cliampRadio = pkgs.writeShellApplication {
    name = "cliamp-radio";
    runtimeInputs = [ pkgs.local.cliamp ];
    text = ''
      exec cliamp --auto-play "''${XDG_CONFIG_HOME:-$HOME/.config}/cliamp/playlists/forte-radio.m3u"
    '';
  };
  defaultImageViewer = "org.gnome.Loupe.desktop";
  pdfDesktop = "org.gnome.Evince.desktop";
  browserDesktop = "brave-browser.desktop";
  webApps = [
    {
      id = "aghbiahbpaijignceidepookljebhfak";
      name = "Google Drive";
      url = "https://drive.google.com/";
    }
    {
      id = "agimnkijcaahngcdmfeangaknmldooml";
      name = "YouTube";
      url = "https://www.youtube.com/";
    }
    {
      id = "fhihpiojkbmbpdjeoajapmgkhlnakfjf";
      name = "Sheets";
      url = "https://docs.google.com/spreadsheets/";
    }
    {
      id = "fmgjjmmmlfnkbppncabfkddbjimcfncm";
      name = "Gmail";
      url = "https://mail.google.com/";
    }
    {
      id = "kefjledonklijopmnomlcbpllchaibag";
      name = "Slides";
      url = "https://docs.google.com/presentation/";
    }
    {
      id = "mpnpojknpmmopombnjdcgaaiekajbnjb";
      name = "Docs";
      url = "https://docs.google.com/document/";
    }
  ];
  mimeDefaults = import ./mime-defaults.nix {
    inherit
      lib
      browserDesktop
      pdfDesktop
      defaultImageViewer
      ;
    telegramDesktop = "org.telegram.desktop.desktop";
    includeGimp = config.desktop.gimpMimeDefaults;
  };
in
{
  home.activation = {
    reloadDesktopServices =
      lib.hm.dag.entryAfter
        [
          "installPackages"
          "linkGeneration"
        ]
        ''
          # Profile switches add D-Bus-activated apps, but the session bus can
          # retain the old service list across the profile symlink change.
          if ${pkgs.systemd}/bin/busctl --user --timeout=5 status org.freedesktop.DBus >/dev/null 2>&1; then
            run ${pkgs.systemd}/bin/busctl --user --timeout=5 call \
              org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig
          fi
        '';

    syncRadioArchivePlaylists = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      PATH=${
        lib.makeBinPath [
          pkgs.local.cliamp
          pkgs.curl
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gnused
        ]
      }:$PATH \
        ${pkgs.bash}/bin/bash ${configDir}/cliamp/sync-radio-archive-playlists.sh || true
    '';

    # The app rewrites settings.json (zoom, Settings UI), so merge the TUI's
    # carried-over preferences instead of linking a read-only file.
    herdrAppSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      settings="${config.xdg.configHome}/herdr-app/settings.json"
      run mkdir -p "$(dirname "$settings")"
      [ -s "$settings" ] || echo '{}' > "$settings"
      if merged=$(${pkgs.jq}/bin/jq '
        .sounds = ((.sounds // {}) + {enabled: false})
        | .theme = {light: "host-light", dark: "host-dark"}
      ' "$settings"); then
        if [ "$merged" != "$(cat "$settings")" ]; then
          run ${pkgs.coreutils}/bin/install -m 600 /dev/stdin "$settings" <<< "$merged"
        fi
      else
        echo "warning: herdr-app settings.json is not valid JSON; left unchanged" >&2
      fi
    '';

    # Mods reject imports through store symlinks; keys need regular files for hot reload.
    # Keep writable runtime copies, while preserving edits before replacing them.
    herdrAppInterface = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      installHerdrAppFile() {
        local source="$1" target="$2"
        if [ -f "$target" ] && ! cmp -s "$source" "$target"; then
          run cp -p "$target" "$target.before-dotfiles-$(date +%s%N)"
        fi
        if [ -L "$target" ]; then
          run rm "$target"
        fi
        if [ ! -f "$target" ] || ! cmp -s "$source" "$target"; then
          run install -m 644 "$source" "$target"
        fi
      }
      run mkdir -p "${config.xdg.configHome}/herdr-app"
      installHerdrAppFile ${configDir + "/herdr-app/keys.json"} \
        "${config.xdg.configHome}/herdr-app/keys.json"
      for name in agent-picker workspacex balance-panes; do
        source="${configDir + "/herdr-app/mods"}/$name"
        target="${config.xdg.configHome}/herdr-app/mods/$name"
        run mkdir -p "$target"
        for file in main.js model.js mod.json; do
          installHerdrAppFile "$source/$file" "$target/$file"
        done
      done
      target="${config.xdg.configHome}/herdr-app/mods/copy-mode"
      run mkdir -p "$target"
      for file in ${upstreamSources.herdrCopyMode}/mods/copy-mode/*; do
        installHerdrAppFile "$file" "$target/$(basename "$file")"
      done
    '';
  };

  xdg.configFile = {
    "xdg-terminal-exec/default".text = "com.mitchellh.ghostty.desktop";
    "mimeapps.list".force = config.desktop.replaceManagedFiles;
    # Direct file, not the config directory: a directory copy drops untracked files.
    "cliamp/radios.toml" = {
      text = builtins.readFile (configDir + "/cliamp/radios.toml");
      force = config.desktop.replaceManagedFiles;
    };
    "cliamp/playlists/forte-radio.m3u" = {
      text = builtins.readFile (configDir + "/cliamp/playlists/forte-radio.m3u");
      force = config.desktop.replaceManagedFiles;
    };
  };

  home.packages = [ cliampRadio ];

  xdg.dataFile = {
    "applications/mimeapps.list".force = config.desktop.replaceManagedFiles;
  }
  // lib.optionalAttrs config.desktop.switchboardMenu {
    "icons/hicolor/512x512/apps/switchboard.png" = {
      source = "${switchboardIcon}/switchboard.png";
      force = config.desktop.replaceManagedFiles;
    };
    "applications/switchboard.desktop" = {
      force = config.desktop.replaceManagedFiles;
      text = ''
        [Desktop Entry]
        Type=Application
        Name=Switchboard
        Comment=Open the Pi Switchboard console
        Exec=brave --app=http://terminus:7420/dashboard/
        Icon=switchboard
        Terminal=false
        Categories=Network;Utility;
        StartupWMClass=brave-terminus
      '';
    };
    "applications/pilot.desktop" = {
      force = config.desktop.replaceManagedFiles;
      text = ''
        [Desktop Entry]
        Type=Application
        Name=Pilot
        Comment=Open the Pilot coordination hub (Board, Inbox, Reviews)
        Exec=brave --app=http://terminus:7421/board
        Icon=switchboard
        Terminal=false
        Categories=Network;Utility;
        StartupWMClass=brave-terminus-pilot
      '';
    };
  }
  // builtins.listToAttrs (
    map (app: {
      name = "applications/chrome-${app.id}-Default.desktop";
      value = {
        force = config.desktop.replaceManagedFiles;
        text = ''
          [Desktop Entry]
          Type=Application
          Name=${app.name}
          Exec=brave --app=${app.url}
          Icon=chrome-${app.id}-Default
          Terminal=false
          Categories=Network;WebBrowser;
        '';
      };
    }) webApps
  );

  xdg.desktopEntries = {
    neovim-ghostty = {
      name = "Neovim";
      genericName = "Text Editor";
      exec = "ghostty -e nvim %F";
      icon = "nvim";
      terminal = false;
      categories = [
        "Utility"
        "TextEditor"
      ];
    };
    cliamp = {
      name = "CLIamp";
      genericName = "Music Player";
      exec = (import (configDir + "/hyprland/settings.nix")).cliampCommand;
      icon = "audio-x-generic";
      terminal = false;
      categories = [
        "AudioVideo"
        "Audio"
        "Player"
      ];
    };
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = mimeDefaults;
    associations.added = mimeDefaults;
    # Himalaya also claims mailto and .eml. Mail is Gmail in Brave, so drop that claim.
    associations.removed = {
      "message/rfc822" = [ "himalaya.desktop" ];
      "x-scheme-handler/mailto" = [ "himalaya.desktop" ];
    };
  };
}
