{ pkgs }:
let
  inherit (pkgs) lib;
  scriptBody =
    path:
    lib.removePrefix "set -euo pipefail\n" (
      lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile path)
    );
in
pkgs.writeShellApplication {
  name = "git-cleanup";
  # Keep git, gh and jq on the caller's PATH so offline fixtures can stub them.
  runtimeInputs = [ ];
  text =
    lib.replaceStrings
      [ "wtclean=wtclean" "prune_git=git" ]
      [ "wtclean=${pkgs.local.wtclean}/bin/wtclean" "prune_git=${pkgs.git}/bin/git" ]
      (scriptBody ./git-cleanup.sh);
}
