{
  config,
  lib,
  pkgs,
  upstreamSources,
  ...
}:
let
  # Pinned arXiv bar widget. Marketplace install is unavailable and expects
  # Omarchy's own bar. Waybar stays the bar; this timer and the popup live here.
  arxivPlugin = upstreamSources.arxivScanner;
  # Same private-use flask the idle bar draws. The -mono name tells the
  # notification card to paint it in the theme text colour.
  arxivNotifyIcon =
    let
      python = pkgs.python3.withPackages (ps: [ ps.pillow ]);
    in
    pkgs.runCommand "arxiv-scanner-mono.png" { nativeBuildInputs = [ python ]; } ''
      font=$(find ${pkgs.nerd-fonts.jetbrains-mono}/share/fonts -name 'JetBrainsMonoNerdFont-Regular.ttf' -print -quit)
      test -n "$font"
      python3 - "$font" "$out" <<'PY'
      import sys
      from PIL import Image, ImageDraw, ImageFont
      font = ImageFont.truetype(sys.argv[1], 420)
      image = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
      draw = ImageDraw.Draw(image)
      glyph = "\uf0c3"
      bbox = draw.textbbox((0, 0), glyph, font=font)
      width = bbox[2] - bbox[0]
      height = bbox[3] - bbox[1]
      if width < 32 or height < 32:
          raise SystemExit("flask glyph did not draw")
      x = (512 - width) / 2 - bbox[0]
      y = (512 - height) / 2 - bbox[1]
      draw.text((x, y), glyph, font=font, fill=(255, 255, 255, 255))
      image.save(sys.argv[2])
      PY
    '';
  arxivScripts =
    pkgs.runCommand "arxiv-scanner-scripts"
      {
        nativeBuildInputs = [ pkgs.patch ];
      }
      ''
        mkdir -p "$out/bin"
        cp ${arxivPlugin}/bin/poll.py ${arxivPlugin}/bin/check-authors.py \
          ${arxivPlugin}/bin/save-settings.sh "$out/bin/"
        chmod -R u+w "$out"
        substituteInPlace "$out/bin/poll.py" \
          --replace-fail '["claude", "-p"' '["${pkgs.local.claude-code}/bin/claude", "-p"' \
          --replace-fail '["omarchy", "notification", "send", "--app-name", "arXiv Scanner", "-u", "normal", title, body],' \
          '["${pkgs.libnotify}/bin/notify-send", "-a", "arXiv Scanner", "-i", "arxiv-scanner-mono", "-u", "normal", "--", title, body],'
        patch --batch -d "$out/bin" -p1 < ${../../../../home/config/hyprland/arxiv/timer-dropin.patch}
        patch --batch -d "$out/bin" -p1 < ${../../../../home/config/hyprland/arxiv/pi-backend.patch}
        # The agents panel's Codex ready flag is a Pi login, not a Codex binary.
        substituteInPlace "$out/bin/poll.py" \
          --replace-fail '"__ARXIV_PI__"' '"${pkgs.local.pi}/bin/pi"'
        rm -f "$out/bin/"*.orig
        patchShebangs "$out/bin"
      '';
  arxivConfig = pkgs.writeText "arxiv-scanner-config.json" ''
    {
      "category": "cs.IR",
      "interestAreas": [
        "hybrid lexical and dense retrieval, including reciprocal rank fusion",
        "query rewriting or expansion for short product and goods descriptions",
        "embedding models, cross-encoders, and rerankers for product search",
        "hierarchical or legal classification of goods, HS codes, and customs tariffs",
        "clarifying questions that narrow an ambiguous product description",
        "sentence-transformer classifiers for product categorization"
      ],
      "watchedAuthors": [],
      "maxAreaMatches": 4,
      "maxWatchedMatches": 3,
      "pollTime": "07:30",
      "aiBackend": "pi",
      "piModel": "openai-codex/gpt-6-astra"
    }
  '';
  # The first shared seed. Activation replaces this exact file and nothing else.
  arxivPreviousConfig = pkgs.writeText "arxiv-scanner-config-previous.json" ''
    {
      "category": "quant-ph",
      "interestAreas": [],
      "watchedAuthors": [],
      "maxAreaMatches": 3,
      "maxWatchedMatches": 3,
      "pollTime": "07:30"
    }
  '';
  install = ''
    mkdir -p "$out/shell/plugins/arxiv"
    cp ${arxivPlugin}/BarWidget.qml ${arxivPlugin}/Backend.qml ${arxivPlugin}/HubConfig.qml \
      ${arxivPlugin}/View.qml ${arxivPlugin}/SettingsForm.qml ${arxivPlugin}/LICENSE "$out/shell/plugins/arxiv/"
    chmod -R u+w "$out/shell/plugins/arxiv"
    substituteInPlace "$out/shell/plugins/arxiv/BarWidget.qml" \
      --replace-fail 'function close() { popupOpen = false }' \
      'function close() { popupOpen = false } function closeForPopoutSwitch() { close() }'
    substituteInPlace "$out/shell/plugins/arxiv/Backend.qml" \
      --replace-fail 'readonly property string pluginDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/prometheus.arxiv-scanner/"' \
      'readonly property string pluginDir: "${arxivScripts}/"'
    patch --batch -d "$out/shell/plugins/arxiv" -p1 < ${../../../../home/config/hyprland/arxiv/pi-widget.patch}
  '';
in
{
  _module.args.panelArxiv = { inherit install; };
  xdg.dataFile."icons/hicolor/512x512/apps/arxiv-scanner-mono.png".source = arxivNotifyIcon;
  # Shared default for a new machine. A panel edit stays local; only the
  # untouched quantum-physics seed is replaced.
  home.activation.arxivScannerConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    config_file=${lib.escapeShellArg "${config.xdg.configHome}/omarchy-arxiv-scanner/config.json"}
    if [[ -L $config_file ]]; then
      :
    elif [[ ! -e $config_file ]] || ${pkgs.diffutils}/bin/cmp -s ${arxivPreviousConfig} "$config_file"; then
      run install -D -m 0600 ${arxivConfig} "$config_file"
    fi
  '';
  systemd.user.services.omarchy-arxiv-scanner = {
    Unit.Description = "arXiv new-submissions scan";
    Service = {
      Type = "oneshot";
      ExecStart = "${arxivScripts}/bin/poll.py";
      ExecStartPost = "-${pkgs.procps}/bin/pkill -RTMIN+10 waybar";
      UMask = "0077";
      TimeoutStartSec = 400;
    };
  };
  systemd.user.timers.omarchy-arxiv-scanner = {
    Unit.Description = "Daily arXiv scan";
    Timer = {
      OnCalendar = "*-*-* 07:30:00";
      Persistent = true;
      AccuracySec = "5min";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
