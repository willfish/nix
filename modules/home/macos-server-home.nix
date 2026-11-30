{ config, lib, ... }:
{
  dotfiles.darwinSystemServices = true;
  launchd.enable = false;
  # This HM revision emits GUI activation even when launchd.enable is false.
  # Old jobs are retired explicitly during handover, not from an SSH switch.
  home.activation.setupLaunchAgents = lib.mkForce (lib.hm.dag.entryAfter [ "writeBoundary" ] "");
  home.activation.requireDarwinSystem = lib.hm.dag.entryBefore [ "writeBoundary" ] ''
    if [ "$(cat /etc/dotfiles/home-generation 2>/dev/null)" != "$newGenPath" ]; then
      echo "Deploy the matching Darwin system before changing this home generation." >&2
      exit 1
    fi
    /bin/launchctl print system/org.nixos.sops-install-secrets >/dev/null
    ${config.privateConfig.darwinSecretsPackage}/bin/darwin-secrets wait --timeout 0
    if [ -e "$HOME/.config/sops-nix/secrets" ] && [ ! -L "$HOME/.config/sops-nix/secrets" ]; then
      echo "Refusing to replace an unmanaged secret directory; inspect it during handover." >&2
      exit 1
    fi
  '';
  home.activation.invalidateDarwinReady =
    lib.hm.dag.entryBetween [ "linkGeneration" "installPackages" ] [ "writeBoundary" ]
      ''
        rm -f ${lib.escapeShellArg "${config.xdg.stateHome}/dotfiles/home-ready"}
      '';
  home.activation.markDarwinReady =
    lib.hm.dag.entryAfter
      (builtins.filter (name: name != "markDarwinReady") (builtins.attrNames config.home.activation))
      ''
        state=${lib.escapeShellArg "${config.xdg.stateHome}/dotfiles"}
        mkdir -p -m 0700 "$state"
        ready=$(mktemp "$state/.home-ready.XXXXXX")
        printf '%s\n' "$newGenPath" > "$ready"
        mv -f "$ready" "$state/home-ready"
      '';
}
