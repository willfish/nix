{
  config,
  lib,
  pkgs,
  ...
}:
let
  toml = pkgs.formats.toml { };
  profileBin = "${config.home.profileDirectory}/bin";
  elephant =
    (pkgs.elephant.override {
      # Do not even load clipboard capture, shell runner, remote search or indexing.
      enabledProviders = [
        "desktopapplications"
        "windows"
        "calc"
        "menus"
        "providerlist"
      ];
    }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [ ../../../home/config/launcher/no-app-arguments.patch ];
        doCheck = false;
      });
  projectsPackage = pkgs.local.launcher-projects;
  projects = pkgs.writeShellApplication {
    name = "launcher-projects";
    runtimeInputs = [
      pkgs.ghostty
      pkgs.neovim
      pkgs.xdg-utils
      pkgs.systemd
    ];
    text = ''exec ${projectsPackage}/bin/launcher-projects "$@"'';
  };
  launcher = pkgs.writeShellApplication {
    name = "hypr-launcher";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
      pkgs.walker
      elephant
    ];
    text = ''
      export PATH=${lib.escapeShellArg profileBin}:"$PATH"
      ${builtins.readFile ../../../home/config/launcher/launch.sh}
    '';
  };
  action = icon: text: keywords: command: {
    inherit icon text keywords;
    actions."menus:default" = command;
  };
  sessionEntries = (import ../../../home/config/hyprland/settings.nix).session.entries;
  sessionMetadata = {
    lock = {
      icon = "";
      keywords = [
        "lock"
        "screen"
      ];
    };
    display-off = {
      icon = "󰍹";
      keywords = [
        "display"
        "screen"
        "monitor"
        "off"
      ];
    };
    display-toggle = {
      icon = "󰍹";
      keywords = [
        "display"
        "screen"
        "monitor"
        "toggle"
      ];
    };
    suspend = {
      icon = "󰒲";
      keywords = [
        "suspend"
        "sleep"
      ];
    };
    hibernate = {
      icon = "";
      keywords = [
        "hibernate"
        "hibernation"
        "sleep"
        "disk"
      ];
    };
    logout = {
      icon = "󰍃";
      keywords = [
        "logout"
        "log out"
        "sign out"
      ];
    };
    reboot = {
      icon = "󰜉";
      keywords = [
        "reboot"
        "restart"
      ];
    };
    poweroff = {
      icon = "";
      keywords = [
        "poweroff"
        "power off"
        "shutdown"
        "shut down"
      ];
    };
  };
  sessionUnit = {
    PartOf = [ "hyprland-session.target" ];
    After = [ "hyprland-session.target" ];
  };
in
{
  config = {
    home.packages = [
      launcher
      projects
      pkgs.inter
    ];

    wayland.windowManager.hyprland.settings.layerrule = [
      {
        name = "walker-glass";
        "match:namespace" = "^walker$";
        blur = true;
        # Walker's layer covers the monitor; don't blur its transparent margins.
        ignore_alpha = 0.2;
      }
      {
        name = "fuzzel-glass";
        "match:namespace" = "^launcher$";
        blur = true;
        ignore_alpha = 0.2;
      }
    ];

    services.elephant = {
      enable = true;
      package = elephant;
      # This HM revision writes config.toml; Elephant expects elephant.toml.
      settings = { };
    };
    services.walker = {
      enable = true;
      systemd.enable = true;
      enableElephantIntegration = true;
      theme = {
        name = "hyprland";
        style = ''@import url("file://${config.xdg.stateHome}/theme-menu/active/walker.css");'';
        layout = {
          layout = builtins.readFile ../../../home/config/launcher/layout.xml;
          keybind = builtins.readFile ../../../home/config/launcher/keybind.xml;
          item_calc = builtins.readFile ../../../home/config/launcher/calc.xml;
        }
        // lib.genAttrs [
          "item_desktopapplications"
          "item_windows"
          "item_providerlist"
          "item_actionmenu"
          "item_dmenu"
          "item_emergency"
          "item_menus"
          "item_menus-daily"
          "item_menus-projects"
          "item_menus-desktop"
          "item_menus-session"
        ] (_: builtins.readFile ../../../home/config/launcher/item.xml);
      };
      settings = {
        close_when_open = true;
        hide_action_hints = false;
        hide_quick_activation = true;
        # Keep the footer compact without removing secondary actions or binds.
        actions_as_menu = true;
        # No query text is ever routed to a shell runner or network provider.
        providers = {
          default = [
            "menus:daily"
            "desktopapplications"
            "calc"
            "windows"
            "menus:projects"
            "menus:desktop"
            "menus:session"
          ];
          empty = [
            "menus:daily"
            "desktopapplications"
            "menus:desktop"
          ];
          max_results = 40;
          prefixes = [
            {
              prefix = ";";
              provider = "providerlist";
            }
            {
              prefix = "=";
              provider = "calc";
            }
            {
              prefix = "$";
              provider = "windows";
            }
            {
              prefix = "/";
              provider = "menus:projects";
            }
            {
              prefix = ":";
              provider = "menus:desktop";
            }
          ];
          actions = {
            "menus:daily" = [
              {
                action = "menus:default";
                label = "open";
                default = true;
                bind = "Return";
                after = "Close";
              }
            ];
            "menus:desktop" = [
              {
                action = "menus:default";
                label = "open";
                default = true;
                bind = "Return";
                after = "Close";
              }
            ];
            "menus:session" = [
              {
                action = "menus:default";
                label = "select";
                default = true;
                bind = "Return";
                after = "Close";
              }
            ];
            "menus:projects" = [
              {
                action = "terminal";
                label = "terminal";
                default = true;
                bind = "Return";
                after = "Close";
              }
              {
                action = "editor";
                label = "editor";
                bind = "ctrl Return";
                after = "Close";
              }
              {
                action = "files";
                label = "files";
                bind = "alt Return";
                after = "Close";
              }
            ];
          };
        };
        placeholders.default = {
          input = "Search apps, do maths, find projects…";
          list = "No matches";
        };
      };
    };

    xdg.configFile = {
      "elephant/calc.toml".source = toml.generate "calc.toml" {
        # Recognise numeric expressions in ordinary searches, without a prefix.
        require_number = true;
        min_chars = 3;
        # Only show successful qalc results, not a flickering placeholder row.
        async = false;
        autosave = false;
      };
      "elephant/elephant.toml".source = toml.generate "elephant.toml" {
        auto_detect_launch_prefix = false;
        # Applications must survive an Elephant restart or a theme change.
        launch_prefix = "${pkgs.systemd}/bin/systemd-run --user --scope --collect --quiet";
        terminal_cmd = "${pkgs.ghostty}/bin/ghostty -e";
      };
      "elephant/desktopapplications.toml".source = toml.generate "desktopapplications.toml" {
        history = true;
        history_when_empty = true;
        only_search_title = false;
        window_integration = true;
        wm_integration = false;
        show_actions = true;
        show_actions_without_query = false;
      };
      "elephant/menus/daily.toml".source = toml.generate "daily-menu.toml" {
        name = "daily";
        name_pretty = "Daily";
        fixed_order = true;
        history = false;
        entries = [
          (action "󰎞" "Today's notes" [ "today" "notes" "daily" ] "${profileBin}/daily-workflow notes")
          (action "󰃭" "Today's agenda" [
            "reminders"
            "calendar"
            "meetings"
            "daily"
          ] "${profileBin}/daily-workflow agenda")
          (action "󰂞" "New reminder" [
            "reminder"
            "timer"
            "alarm"
            "notify"
          ] "${profileBin}/hypr-controls reminders")
          (action "󰊤" "GitHub dashboard" [
            "github"
            "pr"
            "issues"
            "reviews"
          ] "${profileBin}/hypr-controls github")
        ]
        ++ lib.optional config.features.work (
          action "󰄧" "New Relic brief" [
            "newrelic"
            "incidents"
            "monitoring"
            "reports"
          ] "${profileBin}/newrelic-brief show"
        );
      };
      "elephant/menus/desktop.toml".source = toml.generate "desktop-menu.toml" {
        name = "desktop";
        name_pretty = "Desktop";
        icon = "preferences-system";
        history = true;
        entries = [
          (action "" "Pi workspace" [
            "pi"
            "mux"
            "herdr"
            "dot"
            "daily"
          ] "${profileBin}/daily-workflow workspace")
          (action "󰃢" "System cleanup (confirm)" [
            "gcall"
            "garbage"
            "generations"
            "nix"
          ] "${profileBin}/daily-workflow cleanup")
          (action "󰸌" "Appearance" [ "theme" "colours" "wallpaper" ] "${profileBin}/theme-menu")
          (action "󰸉" "Pick wallpaper" [
            "wallpaper"
            "background"
            "image"
          ] "${profileBin}/hypr-wallpaper-picker")
          (action "󰕾" "Audio controls" [ "volume" "microphone" "sound" ] "${profileBin}/hypr-controls audio")
          (action "" "Bluetooth controls" [ "headphones" "pair" ] "${profileBin}/hypr-controls bluetooth")
          (action "󰖩" "Network controls" [ "wifi" "internet" "vpn" ] "${profileBin}/hypr-controls network")
          (action "󰖂" "Tailscale" [ "vpn" "tailnet" "taildrop" ] "${profileBin}/hypr-controls tailscale")
          (action "󰍹" "Display & brightness" [
            "monitor"
            "screen"
            "scale"
            "brightness"
          ] "${profileBin}/hypr-controls monitor")
          (action "󰁹" "Power & battery" [
            "battery"
            "power"
            "profile"
            "charge"
          ] "${profileBin}/hypr-controls power")
          (action "󰖔" "Toggle Night Light" [
            "nightlight"
            "redshift"
            "hyprsunset"
            "warm"
          ] "${profileBin}/hypr-nightlight toggle")
          (action "󰍛" "System monitor (OmaStats)" [
            "stats"
            "cpu"
            "gpu"
            "memory"
            "processes"
          ] "${profileBin}/hypr-controls stats")
          (action "󰚩" "Herdr sessions" [
            "herdr"
            "agents"
            "sessions"
            "terminal"
          ] "${profileBin}/hypr-controls herdr")
          (action "󰥔" "World clock (Elsewhen)" [
            "elsewhen"
            "timezone"
            "world"
            "clock"
          ] "${profileBin}/hypr-controls elsewhen")
          (action "󰄀" "Webcam controls" [
            "webcam"
            "camera"
            "video"
            "exposure"
          ] "${profileBin}/hypr-controls webcam")
          (action "󰋩" "Camera background" [
            "camera"
            "webcam"
            "background"
            "blur"
            "obs"
            "teams"
            "virtual"
          ] "${profileBin}/hypr-controls camera-bg")
          (action "󰂚" "Notification center" [
            "notifications"
            "history"
            "alerts"
            "dnd"
          ] "${profileBin}/hypr-notifications")
          (action "" "Quake console" [
            "quake"
            "qconsole"
            "scratchpad"
            "terminal"
          ] "${profileBin}/hypr-qconsole")
          (action "" "Session menu" [ "session" "system menu" ] "${profileBin}/hypr-session menu")
        ];
      };
      "elephant/menus/session.toml".source = toml.generate "session-menu.toml" {
        name = "session";
        name_pretty = "Session";
        icon = "system-shutdown";
        # Explicit searches only: do not promote power actions into recent items.
        history = false;
        entries = map (
          entry:
          let
            metadata = sessionMetadata.${entry.action};
          in
          action metadata.icon (
            entry.label + lib.optionalString entry.confirm " (confirm)"
          ) metadata.keywords "${profileBin}/hypr-session select ${lib.escapeShellArg entry.action}"
        ) sessionEntries;
      };
      "elephant/menus/projects.lua".text = ''
        Name = "projects"
        NamePretty = "Projects"
        Icon = "folder"
        Cache = false
        History = true
        SearchName = true
        Actions = {
          terminal = "${projects}/bin/launcher-projects open %VALUE% terminal",
          editor = "${projects}/bin/launcher-projects open %VALUE% editor",
          files = "${projects}/bin/launcher-projects open %VALUE% files"
        }
        function GetEntries()
          local handle = io.popen("${projects}/bin/launcher-projects list")
          if not handle then return {} end
          local data = handle:read("*a")
          handle:close()
          local ok, entries = pcall(jsonDecode, data)
          if not ok then return {} end
          return entries
        end
      '';
    };

    systemd.user.services = {
      elephant = {
        Unit = sessionUnit;
        Install.WantedBy = lib.mkForce [ "hyprland-session.target" ];
        Service = {
          Environment = [
            "PATH=${profileBin}:${
              lib.makeBinPath [
                # Launched apps inherit this PATH; their wrappers expect coreutils.
                pkgs.coreutils
                pkgs.wl-clipboard
                pkgs.systemd
                pkgs.xdg-utils
              ]
            }"
          ];
          UMask = "0077";
          MemoryLow = "64M";
          ManagedOOMPreference = "avoid";
        };
      };
      walker = {
        Unit = sessionUnit;
        Install.WantedBy = lib.mkForce [ "hyprland-session.target" ];
        Service = {
          ExecStartPre = "${profileBin}/hypr-theme-seed";
          # Walker invokes the Elephant CLI as well as using its socket.
          Environment = [ "PATH=${lib.makeBinPath [ elephant ]}:${profileBin}" ];
          MemoryLow = "64M";
          ManagedOOMPreference = "avoid";
        };
      };
    };
  };
}
