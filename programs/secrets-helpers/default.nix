{ pkgs }:
let
  inherit (pkgs) lib;
  scriptBody = path: lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile path);
in
{
  read-sops-secret = pkgs.writeShellApplication {
    name = "read-sops-secret";
    bashOptions = [ ];
    runtimeInputs = [ pkgs.fzf ];
    text = scriptBody ./read-sops-secret.sh;
  };
  totp-from-sops = pkgs.writeShellApplication {
    name = "totp-from-sops";
    bashOptions = [ ];
    runtimeInputs = [
      pkgs.oath-toolkit
      pkgs.coreutils
      pkgs.fzf
    ];
    text = scriptBody ./totp-from-sops.sh;
  };
  totp-sops-import = pkgs.writeShellApplication {
    name = "totp-sops-import";
    bashOptions = [ ];
    runtimeInputs = [
      pkgs.oath-toolkit
      pkgs.sops
      pkgs.jq
      pkgs.coreutils
      pkgs.gnugrep
    ];
    text = scriptBody ./totp-sops-import.sh;
  };
}
