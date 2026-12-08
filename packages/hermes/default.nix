# Preserve the installed Hermes release and its upstream Python/pnpm locks.
# Upstream v0.23.6's single nix/pnpm-deps-hash matches x86_64-linux; pin the
# aarch64-darwin store hash until upstream tracks per-platform hashes.
{ hermesInput, system }:
let
  pkgs = import hermesInput.inputs.nixpkgs { inherit system; };
  darwinCallPackage =
    path: args:
    pkgs.callPackage path (
      args
      // pkgs.lib.optionalAttrs (baseNameOf path == "lib.nix") {
        fetchPnpmDeps =
          attrs:
          pkgs.fetchPnpmDeps (
            attrs
            // {
              hash = "sha256-w9iAUM/4/ASx8XT5+Fx92PyfwRwplpmleWX5JrUbT7s=";
            }
          );
      }
    );
  pkg =
    if system == "aarch64-darwin" then
      hermesInput.packages.${system}.default.override { callPackage = darwinCallPackage; }
    else
      hermesInput.packages.${system}.default;
in
pkg.overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    sourceRevision = hermesInput.rev;
  };
})
