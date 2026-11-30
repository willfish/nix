# Package just the selected theme's data. The catalogue carries filenames, so
# installing Home Manager does not keep every theme's artwork in its closure.
{ lib, pkgs }:
theme:
let
  files = [
    "${theme.source}/colors.toml"
  ]
  ++ lib.filter (p: p != null) [
    theme.btop
    theme.unlock
  ]
  ++ theme.licenses;
in
pkgs.runCommandLocal "omarchy-theme-${theme.name}" { } ''
  mkdir -p "$out/backgrounds"
  cp -- ${lib.escapeShellArgs files} "$out/"
  ${lib.optionalString (theme.backgrounds != [ ]) ''
    cd ${lib.escapeShellArg theme.backgroundDir}
    cp -- ${lib.escapeShellArgs theme.backgrounds} "$out/backgrounds/"
  ''}
''
