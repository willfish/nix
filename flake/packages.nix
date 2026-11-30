{
  perSystem =
    { lib, pkgs, ... }:
    {
      packages =
        builtins.removeAttrs pkgs.local [ "telegram-theme" ]
        //
          lib.mapAttrs' (name: package: lib.nameValuePair "theme-${name}" package)
            (import ../modules/home/desktop/themes/omarchy.nix { inherit lib pkgs; }).packages;
    };
}
