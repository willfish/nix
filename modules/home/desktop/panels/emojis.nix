{
  pkgs,
  upstreamSources,
  panelShell,
  ...
}:
let
  # Drop-in for the stock emoji overlay. Waybar is not involved: this is a
  # centred picker, opened with Super+Ctrl+E.
  emojiPlugin = upstreamSources.omarchyEmojis;
  # Remember the window that had focus when the shortcut was pressed.
  # Focus follows the mouse, so the click that picks an emoji would otherwise
  # paste into whatever is under the pointer.
  emojiRemember = pkgs.writeShellApplication {
    name = "hypr-emoji-remember";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
      pkgs.coreutils
    ];
    text = ''
      dest="''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/emoji-target"
      install -d -m 700 -- "$(dirname "$dest")"
      umask 077
      hyprctl activewindow -j | jq -r '.address // ""' >"$dest"
    '';
  };
  open = pkgs.writeShellApplication {
    name = "hypr-emojis";
    runtimeInputs = [
      emojiRemember
      panelShell
    ];
    text = ''
      hypr-emoji-remember
      exec omarchy-shell shell toggle omarchy.emojis
    '';
  };
  # Use Hex's Wayland virtual-keyboard backend, but type the emoji directly:
  # insertion must not depend on an app's paste shortcut or the running harness.
  emojiInsert = pkgs.writeShellApplication {
    name = "omarchy-menu-emoji-insert";
    runtimeInputs = [
      pkgs.wl-clipboard
      pkgs.wtype
      pkgs.coreutils
      pkgs.hyprland
      pkgs.jq
      pkgs.libnotify
    ];
    text = ''
      emoji=''${1:-}
      [[ -n $emoji ]] || exit 0
      printf '%s' "$emoji" | wl-copy --type 'text/plain;charset=utf-8'
      target="''${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/emoji-target"
      address=
      if [[ -f $target ]]; then
        IFS= read -r address <"$target" || true
        rm -f -- "$target"
      fi
      if [[ -n $address ]]; then
        hyprctl dispatch focuswindow "address:$address" >/dev/null
        for _ in {1..25}; do
          current=$(hyprctl activewindow -j | jq -r '.address // empty')
          [[ $current == "$address" ]] && break
          sleep 0.02
        done
        if [[ $current != "$address" ]]; then
          notify-send -a Emojis 'Could not restore input focus' 'The emoji is available on the clipboard.'
          exit 1
        fi
      fi
      # Let the picker release the keyboard before sending any text.
      if ! wtype -s 200 -- "$emoji"; then
        notify-send -a Emojis 'Could not insert emoji' 'The emoji is available on the clipboard.'
        exit 1
      fi
    '';
  };
  install = ''
    mkdir -p "$out/shell/plugins/emojis"
    cp ${emojiPlugin}/BetterEmojis.qml ${emojiPlugin}/EmojiData.js ${emojiPlugin}/emojis.json \
      ${emojiPlugin}/LICENSE "$out/shell/plugins/emojis/"
    chmod -R u+w "$out/shell/plugins/emojis"
    substituteInPlace "$out/shell/plugins/emojis/BetterEmojis.qml" \
      --replace-fail 'root.omarchyPath + "/bin/omarchy-menu-emoji-insert"' \
      '"${emojiInsert}/bin/omarchy-menu-emoji-insert"'
  '';
in
{
  _module.args.panelEmojis = { inherit install open; };
}
