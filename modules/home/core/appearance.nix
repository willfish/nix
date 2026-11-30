{
  config,
  lib,
  pkgs,
  ...
}:
let
  catalogue = import ../desktop/themes/palettes.nix;
  desktopSettings = import ../../../home/config/hyprland/settings.nix;
  desktopAppearance = desktopSettings.appearance;
  omarchyFontconfig = import ../../../home/config/fontconfig/omarchy-conf.nix {
    inherit (desktopAppearance) font serifFont monoFont;
    emoji = "Noto Color Emoji";
    arabic = "Noto Naskh Arabic";
    urdu = "Noto Nastaliq Urdu";
  };
  pointer = desktopSettings.cursor;
  ghosttyConfig = builtins.readFile ../../../home/config/ghostty/config;
  defaultHost = config.theme.default;
  theme = catalogue.${defaultHost};
  runtime = import ../desktop/themes/runtime.nix {
    inherit
      config
      lib
      pkgs
      catalogue
      defaultHost
      ;
  };
  render = import ../desktop/themes/render.nix { inherit lib; };
  btopTheme = import ../desktop/themes/btop.nix { inherit lib; };
  btopFile = builtins.toFile "host.theme" (
    btopTheme theme.herdr.name theme.${theme.nativeMode or "dark"}
  );
  batThemes = lib.genAttrs [ "light" "dark" ] (mode: render.tmTheme "host-${mode}" theme.${mode});
  batFile =
    mode:
    if config.features.desktop then
      runtime.file "bat-${mode}"
    else
      builtins.toFile "host-bat-${mode}.tmTheme" batThemes.${mode};
  piThemes = lib.genAttrs [ "light" "dark" ] (
    mode: builtins.toFile "host-${mode}.json" (builtins.toJSON (render.pi "host-${mode}" theme.${mode}))
  );
  piFile =
    mode: if config.features.desktop then runtime.file "host-${mode}.json" else piThemes.${mode};
in
{
  _module.args.hostTheme = theme;
  _module.args.piThemeArgs =
    if config.features.desktop then
      "--theme ${runtime.state}/active/host-light.json --theme ${runtime.state}/active/host-dark.json --use-theme host-light/host-dark"
    else
      "--theme ${piThemes.light} --theme ${piThemes.dark} --use-theme host-light/host-dark";

  # theme-menu selects a content-addressed GTK theme so Brave also reloads
  # same-mode palette changes. Do not pin gtk.theme in settings.ini or dconf.
  home.packages =
    (with pkgs; [
      nerd-fonts.jetbrains-mono
      liberation_ttf
      noto-fonts-color-emoji
    ])
    ++ lib.optionals config.features.desktop [
      pkgs.noto-fonts
      pkgs.noto-fonts-cjk-sans
      runtime.package
      runtime.gtkThemes
      pkgs.adw-gtk3
    ];

  fonts.fontconfig = {
    enable = true;
    configFile.omarchy = {
      enable = true;
      label = "omarchy";
      priority = 90;
      text = omarchyFontconfig;
    };
  };

  programs.btop = {
    enable = true;
    settings = {
      color_theme = "host";
      theme_background = true;
      truecolor = true;
      # The config is managed. Saving on exit would rewrite the Nix file and
      # can drop the selected theme name.
      save_config_on_exit = false;
    };
  };

  programs.fish.interactiveShellInit = lib.mkAfter (
    builtins.readFile ../../../home/config/fish/host-colours.fish
  );

  home.file = {
    # Keep ownership of the existing directory symlink for a clean HM migration.
    ".config/ghostty" = lib.mkIf pkgs.stdenv.isLinux {
      source = pkgs.linkFarm "host-ghostty" [
        {
          name = "config";
          path = pkgs.writeText "ghostty-config" (
            (
              if config.features.desktop then
                builtins.replaceStrings
                  [ ''font-family = "JetBrainsMono Nerd Font"'' "font-size = 12" ]
                  [
                    ''font-family = "${desktopAppearance.monoFont}"''
                    "font-size = ${toString desktopAppearance.fontSize}"
                  ]
                  ghosttyConfig
              else
                ghosttyConfig
            )
            + ''
              theme = light:host-light,dark:host-dark
            ''
          );
        }
        {
          name = "themes/host-dark";
          path =
            if config.features.desktop then
              runtime.file "ghostty-dark"
            else
              pkgs.writeText "ghostty-dark" (render.ghostty theme.dark);
        }
        {
          name = "themes/host-light";
          path =
            if config.features.desktop then
              runtime.file "ghostty-light"
            else
              pkgs.writeText "ghostty-light" (render.ghostty theme.light);
        }
      ];
    };
    ".pi/agent/themes/host-dark.json".source = piFile "dark";
    ".pi/agent/themes/host-light.json".source = piFile "light";
    ".config/nvim/host-palettes.json" =
      if config.features.desktop then
        {
          source = runtime.file "host-palettes.json";
        }
      else
        {
          text = builtins.toJSON {
            dark = lib.mapAttrs (_: c: "#${c}") theme.dark;
            light = lib.mapAttrs (_: c: "#${c}") theme.light;
          };
        };
    ".config/nvim/lua/host-theme.lua".source = ../../../home/config/nvim/host-theme.lua;
    # Included by git. Theme-menu rewrites the target when the palette changes.
    ".config/git/delta-host".source =
      if config.features.desktop then
        runtime.file "delta"
      else
        pkgs.writeText "delta-host" (render.deltaFragment theme);
  };

  xdg.configFile = {
    # bat/delta pick these up through bat's theme cache; both modes are
    # installed so a light/dark swap is a BAT_THEME change, not a rebuild.
    "bat/themes/host-dark.tmTheme".source = batFile "dark";
    "bat/themes/host-light.tmTheme".source = batFile "light";

    "btop/themes/host.theme".source =
      if config.features.desktop then runtime.file "btop.theme" else btopFile;
  }
  // lib.optionalAttrs config.features.desktop {
    "theme-menu/catalogue.json".source = runtime.manifest;
  };

  gtk = lib.mkIf config.features.desktop {
    enable = true;
    font = {
      package = pkgs.liberation_ttf;
      name = desktopAppearance.font;
      size = desktopAppearance.fontSize;
    };
    theme = null;
    gtk4.theme = null;
    iconTheme = {
      package = pkgs.yaru-theme;
      name = "Yaru-blue";
    };
  };

  # Same pointer as an Omarchy session: Adwaita at 24px, including the
  # default theme index Arch's default-cursors package would install.
  home.pointerCursor = lib.mkIf config.features.desktop {
    package = pkgs.adwaita-icon-theme;
    name = pointer.theme;
    inherit (pointer) size;
    gtk.enable = true;
    x11.enable = true;
  };
  home.sessionVariables.HYPRCURSOR_SIZE = lib.mkIf config.features.desktop (toString pointer.size);

  home.activation = {
    # bat (and delta through it) only see newly installed .tmTheme files after
    # a cache rebuild, so register both host themes on every activation.
    rebuildBatCache = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${pkgs.bat}/bin/bat cache --build
    '';
    # dconfSettings clears keys this generation no longer manages, including
    # a previously pinned gtk-theme. Publish after that, or the light theme
    # returns and context menus ignore the selection.
    applySelectedPalette = lib.mkIf config.features.desktop (
      lib.hm.dag.entryAfter [ "dconfSettings" ] ''
        run ${runtime.package}/bin/theme-menu --reapply
      ''
    );
    # GTK file dialogs keep the previous interface font, and the portal keeps
    # the previous theme, for the life of xdg-desktop-portal-gtk.
    reloadGtkPortal = lib.mkIf config.features.desktop (
      lib.hm.dag.entryAfter [ "applySelectedPalette" ] ''
        if [ -n "''${XDG_RUNTIME_DIR:-}" ] && [ -S "''${XDG_RUNTIME_DIR}/bus" ]; then
          run ${pkgs.systemd}/bin/systemctl --user try-restart xdg-desktop-portal-gtk.service || true
        fi
      ''
    );
  };
}
