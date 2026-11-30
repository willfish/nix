{
  imports = [
    ./packages.nix
    ./minimal.nix
    ./antigravity-cli.nix
  ];

  features.development = true;
  features.headlessBrowser = true;
}
