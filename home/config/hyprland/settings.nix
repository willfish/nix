# User-facing Hyprland session settings. The theme renderer imports this file
# and reads appearance.font, monoFont, fontSize, rounding and borderSize.
# Leave palette null to follow the host's default theme-menu selection.
# paletteOverrides are six-digit Base16 tokens, no hash, merged onto every
# named palette before desktop assets are rendered.
#
# Theme-menu publishes, and this session sources or includes:
#   ~/.local/state/theme-menu/active/hyprland.conf
#   ~/.local/state/theme-menu/active/fuzzel.ini
#   ~/.local/state/theme-menu/active/waybar.css
#   ~/.local/state/theme-menu/active/hyprlock.conf
# hyprlock.conf must be variables only ($theme_*). Repeat categories add
# widgets; the main config owns every lock-screen widget.
rec {
  appearance = {
    # null uses the host default; otherwise use a theme ID such as "nord".
    # A saved theme-menu selection takes precedence. Each theme owns its mode.
    palette = null;
    # Boot artwork is embedded in the initrd: rebuild the system to change it.
    # null uses the host default; unlike palette, menu selections cannot win.
    bootPalette = null;
    inherit (import ../../../modules/shared/fonts.nix)
      font
      serifFont
      monoFont
      fontSize
      ;
    rounding = 8;
    borderSize = 2;
    gapsIn = 5;
    gapsOut = 8;
    floatGaps = 8;
    activeOpacity = 1.0;
    inactiveOpacity = 1.0;
    blur = true;
    shadow = true;
    shadowRange = 4;
    # Null keeps the sourced theme colour. A value is a Hyprland colour.
    colors = {
      activeBorder = null;
      inactiveBorder = null;
      shadow = null;
      shadowInactive = null;
    };
    # Applied to the selected palette for both the fallback renderer and,
    # via appearance.nix, every runtime named palette.
    paletteOverrides = {
      light = { };
      dark = { };
    };
  };

  # All upstream default themes include their matching wallpaper.
  wallpaper = {
    mode = "fill";
    # Rotate the picked theme's backgrounds. 0 keeps the first image.
    intervalMinutes = 5;
    # Optional absolute image paths by palette ID and mode, e.g.
    # overrides.tokyo-night.dark = "/home/william/Pictures/wallpaper.png";
    # An override is one image, so it does not rotate.
    overrides = { };
  };

  # Omarchy does not name a pointer theme. Arch default-cursors inherits
  # Adwaita, and default/hypr/envs.lua sets both cursor sizes to 24.
  # looknfeel.lua hides the pointer while typing and warps it on workspace change.
  cursor = {
    theme = "Adwaita";
    size = 24;
    hideOnKeyPress = true;
    warpOnChangeWorkspace = 1;
  };

  window = {
    layout = "dwindle";
    preserveSplit = true;
    # Hyprland 0.55 has no cursor-follows-focus.
    focusFollowsCursor = true;
    resizeOnBorder = true;
    naturalScroll = true;
    keyboardLayout = "us";
  };

  launcher = {
    width = 40;
    lines = 12;
    anchor = "center";
    terminal = "ghostty";
    matchMode = "fzf";
    layer = "overlay";
  };

  bar = {
    position = "left";
    width = 48;
    opacity = 0.92;
    traySpacing = 12;
    sessionLabel = "⏻";
    commands = {
      launcher = "hypr-launcher";
      files = "nautilus --new-window";
      audio = "hypr-controls audio";
      network = "hypr-controls network";
      bluetooth = "hypr-controls bluetooth";
      tailscale = "hypr-controls tailscale";
      battery = "hypr-controls power";
      monitor = "hypr-controls monitor";
      elsewhen = "hypr-controls elsewhen";
      calendar = "hypr-controls calendar";
      weather = "hypr-controls weather";
      arxiv = "hypr-controls arxiv";
      agents = "hypr-controls agents";
      herdr = "hypr-controls herdr";
      stats = "hypr-controls stats";
      webcam = "hypr-controls webcam";
      github = "hypr-controls github";
      nightlight = "hypr-nightlight toggle";
      notifications = "hypr-notifications";
      music = cliampCommand;
      power = "hypr-session menu";
    };
    modulesLeft = [
      "custom/launcher"
      "custom/pilot"
      "custom/agents"
      "custom/herdr"
      "custom/recording"
      "hyprland/workspaces"
    ];
    modulesCenter = [ "clock" ];
    modulesRight = [
      "group/controls"
      "tray"
      "pulseaudio#microphone"
      "network"
      "custom/tailscale"
      "custom/weather"
      "custom/arxiv"
      "battery"
    ];
    # Native Waybar options override individual widget defaults.
    widgets = {
      "group/controls" = {
        orientation = "inherit";
        drawer = {
          transition-duration = 200;
          click-to-reveal = true;
          transition-left-to-right = false;
          children-class = "secondary-controls";
        };
        modules = [
          "custom/controls"
          "pulseaudio"
          "bluetooth"
          "custom/monitor"
          "custom/nightlight"
          "custom/stats"
          "custom/webcam"
          "custom/github"
          "custom/media"
          "idle_inhibitor"
          "custom/notifications"
          "custom/session"
        ];
      };
      "custom/controls" = {
        format = "";
        tooltip-format = "More controls · click to expand or collapse";
      };
    };
  };

  workspaces = 9;

  # null keeps ~/Pictures/Screenshots.
  # Native Satty settings; capture and selection belong to Grimblast.
  screenshot = {
    directory = null;
    satty.general = {
      early-exit = false;
      copy-command = "wl-copy --type image/png";
      actions-on-enter = [
        "save-to-file"
        "save-to-clipboard"
        "exit"
      ];
      actions-on-escape = [ "exit" ];
      default-fill-shapes = true;
      corner-roundness = 0;
      floating-hack = true;
    };
  };

  # Menu rows only. Direct hypr-session lock|display-toggle do not confirm.
  # confirmText is the verb in "Yes, <confirmText>".
  session = {
    prompt = "Session > ";
    confirmNo = "No";
    confirmYes = "Yes,";
    entries = [
      {
        label = "Lock";
        action = "lock";
        confirm = false;
        confirmText = "lock";
      }
      {
        label = "Display off";
        action = "display-off";
        confirm = false;
        confirmText = "display off";
      }
      {
        label = "Suspend";
        action = "suspend";
        confirm = false;
        confirmText = "suspend";
      }
      {
        label = "Hibernate";
        action = "hibernate";
        confirm = false;
        confirmText = "hibernate";
      }
      {
        label = "Log out";
        action = "logout";
        confirm = true;
        confirmText = "log out";
      }
      {
        label = "Reboot";
        action = "reboot";
        confirm = true;
        confirmText = "reboot";
      }
      {
        label = "Power off";
        action = "poweroff";
        confirm = true;
        confirmText = "power off";
      }
    ];
  };

  floating.rules = [
    {
      name = "satty";
      class = "^com\\.gabm\\.satty$";
      float = true;
    }
  ];

  # New windows, not already-open ones. Super shortcuts still focus an app wherever it is.
  # Web apps stay floating; only the main Brave window is the browser.
  # YouTube is the app-mode window and opens on workspace 3, not with Brave.
  workspace.rules = [
    {
      name = "browser";
      class = "^brave-browser$";
      workspace = 1;
    }
    {
      name = "slack";
      class = "^(slack|Slack)$";
      workspace = 2;
    }
    {
      name = "telegram";
      class = "^(org\\.telegram\\.desktop|TelegramDesktop)$";
      workspace = 2;
    }
    {
      name = "discord";
      class = "^(discord|Discord)$";
      workspace = 2;
    }
    {
      name = "youtube";
      class = "^brave-www[.]youtube[.]com.*";
      workspace = 3;
    }
    {
      name = "cliamp";
      class = "^com\\.william\\.cliamp$";
      workspace = 3;
    }
    {
      name = "spotify";
      title = "^Omarchy Spotify$";
      workspace = 3;
    }
  ];

  idle = {
    # Omarchy's idle order: animated wordmark, then lock, then display off.
    screensaverSeconds = 150;
    lockSeconds = 600;
    displayOffSeconds = 900;
  };

  # Own window class so Super+P can focus CLIamp without focusing Ghostty.
  # The title match covers a player opened before that class existed.
  # Bare cliamp still starts on its three built-in streams.
  cliampCommand = "hypr-open com.william.cliamp ghostty --class=com.william.cliamp -e cliamp-radio";

  # Shortcuts: WASD focus, Super+X launcher, Super+K keybindings,
  # Super+Shift+T theme menu. Super+V records a region; press it again to stop.
  # Super+Alt+V does the same with a camera square and the microphone.
  # Ctrl+Super+V records only the camera and microphone, for a video message.
  # Super+Shift+B toggles output power through DPMS.
  # Super+Escape locks without a confirmation. The session menu confirms
  # logout, reboot and power off.
  # Daily apps: Super+Enter opens a new Ghostty. Hyprland names that
  # key Return. Super+B, Super+C, Super+T, Super+E, Super+P, Super+O and
  # Super+Y focus Brave, Slack, Telegram, Nautilus, CLIamp, Spotify or
  # YouTube, or launch them when they are not open. A second press focuses
  # the open window from any workspace. Discord and LibreOffice stay on the
  # launcher. Spotify is the Quickshell player, not the official desktop
  # client. YouTube is the Brave app window, so its class is matched by prefix.
  # bindd lines are described keybinds. Super+K reads those descriptions.
  # mainMod is $mainMod. Number keys use workspaceMod and workspaceMoveMod;
  # they are not hardcoded in the module.
  bindings = {
    mainMod = "SUPER";
    workspaceMod = "SUPER";
    workspaceMoveMod = "SUPER SHIFT";
    bindd = [
      "SUPER, K, Keybindings, exec, omarchy-menu-keybindings"
      "SUPER, Q, Close window, killactive,"
      "SUPER, F, Full screen, fullscreen, 0"
      "SUPER, G, Toggle window floating, togglefloating,"
      "SUPER SHIFT, G, Toggle agent usage, exec, hypr-controls agents"
      "SUPER, grave, Quake console, exec, hypr-qconsole"
      "SUPER, comma, Act on notification, exec, hypr-notifications act"
      "SUPER ALT, comma, Dismiss notification, exec, hypr-notifications dismiss-one"
      "SUPER SHIFT, comma, Dismiss all notifications, exec, hypr-notifications dismiss-all"
      "SUPER SHIFT ALT, comma, Replay notifications, exec, hypr-notifications replay"
      "SUPER CTRL, comma, Notification keyboard mode, exec, hypr-notifications keyboard"
      "SUPER CTRL ALT, comma, Toggle Do Not Disturb, exec, hypr-notifications dnd"
      "SUPER, Delete, Notification center, exec, hypr-notifications"
      "SUPER ALT, R, New reminder, exec, hypr-controls reminders"
      "SUPER ALT, N, Toggle night light, exec, hypr-nightlight toggle"
      "SUPER ALT, W, Pick wallpaper, exec, hypr-wallpaper-picker"
      "SUPER, W, Focus on above window, movefocus, u"
      "SUPER, A, Focus on left window, movefocus, l"
      "SUPER, S, Focus on below window, movefocus, d"
      "SUPER, D, Focus on right window, movefocus, r"
      "SUPER SHIFT, W, Move window up, movewindow, u"
      "SUPER SHIFT, A, Move window left, movewindow, l"
      "SUPER SHIFT, S, Move window down, movewindow, d"
      "SUPER SHIFT, D, Move window right, movewindow, r"
      "SUPER, X, Launch apps, exec, hypr-launcher"
      "SUPER, Return, Terminal, exec, ghostty"
      "SUPER, B, Browser, exec, hypr-open brave-browser brave"
      "SUPER, C, Slack, exec, hypr-open slack:Slack slack"
      "SUPER, T, Telegram, exec, hypr-open org.telegram.desktop:TelegramDesktop Telegram"
      "SUPER, E, File manager, exec, hypr-open org.gnome.Nautilus nautilus --new-window"
      "SUPER CTRL, E, Emojis, exec, hypr-emojis"
      "SUPER, P, CLIamp, exec, ${cliampCommand}"
      "SUPER, O, Spotify, exec, hypr-spotify-focus"
      "SUPER, Y, YouTube, exec, hypr-open 'brave-www.youtube.com*' brave --app=https://www.youtube.com/"
      "SUPER SHIFT, T, Theme menu, exec, theme-menu"
      "SUPER SHIFT, left, Previous wallpaper, exec, hypr-wallpaper-cycle previous"
      "SUPER SHIFT, right, Next wallpaper, exec, hypr-wallpaper-cycle next"
      "SUPER SHIFT, B, Toggle display power, exec, hypr-session display-toggle"
      "SUPER, Escape, Lock system, exec, hypr-session lock"
      "SUPER SHIFT, Escape, System menu, exec, hypr-session menu"
      "CTRL SHIFT, S, Screenshot, exec, grimblast save area - | satty --filename -"
      ", Print, Screenshot, exec, grimblast save area - | satty --filename -"
    ];
    bindle = [
      ", XF86AudioRaiseVolume, exec, hypr-osd-control vol-up"
      ", XF86AudioLowerVolume, exec, hypr-osd-control vol-down"
      ", XF86AudioMute, exec, hypr-osd-control vol-mute"
      ", XF86AudioMicMute, exec, hypr-osd-control mic-mute"
      ", XF86AudioPlay, exec, hypr-osd-control media-play"
      ", XF86AudioPause, exec, hypr-osd-control media-play"
      ", XF86AudioNext, exec, hypr-osd-control media-next"
      ", XF86AudioPrev, exec, hypr-osd-control media-prev"
      ", XF86MonBrightnessUp, exec, hypr-osd-control brightness-up"
      ", XF86MonBrightnessDown, exec, hypr-osd-control brightness-down"
    ];
    bindr = [ "SUPER, Super_L, exec, hypr-launcher" ];
    bindm = [
      "SUPER, mouse:272, movewindow"
      "SUPER, mouse:273, resizewindow"
    ];
    # Hex follows compositor focus and leaves prompt submission to the user.
    # CLI controls avoid portal IDs changing with Hex's configured shortcut.
    dictation = [
      "SUPER, space, Hex: dictate, exec, hex dictation toggle"
      "SUPER SHIFT, space, Hex: paste last dictation, exec, hex paste-last"
      "SUPER SHIFT, V, Hex: settings, exec, hex"
    ];
  };
}
