{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem =
    {
      config,
      lib,
      pkgs,
      system,
      ...
    }:
    let
      fishSyntax = pkgs.writeShellApplication {
        name = "check-fish-syntax";
        runtimeInputs = [ pkgs.fish ];
        text = builtins.readFile ../scripts/check-fish-syntax;
      };
      eclintFiles = pkgs.writeShellApplication {
        name = "eclint-files";
        runtimeInputs = [ pkgs.eclint ];
        text = builtins.readFile ../scripts/eclint-files;
      };
      preCommitCheck = inputs.pre-commit-hooks.lib.${system}.run {
        src = inputs.self;
        configPath = ".pre-commit-config-nix.yaml";
        package = pkgs.prek;
        hooks = {
          check-added-large-files = {
            enable = true;
            stages = lib.mkForce [ "pre-commit" ];
          };
          check-case-conflicts.enable = true;
          check-json.enable = true;
          check-merge-conflicts.enable = true;
          check-yaml.enable = true;
          deadnix.enable = true;
          detect-private-keys.enable = true;
          eclint = {
            enable = true;
            entry = "${eclintFiles}/bin/eclint-files";
          };
          end-of-file-fixer.enable = true;
          fish-syntax = {
            enable = true;
            name = "fish-syntax";
            description = "Check Fish scripts parse correctly";
            entry = "${fishSyntax}/bin/check-fish-syntax";
            types = [ "text" ];
          };
          nil.enable = true;
          shellcheck.enable = true;
          shellcheck.excludes = [ "^\\.envrc$" ];
          statix = {
            enable = true;
            settings.config = ".statix.toml";
          };
          treefmt = {
            enable = true;
            package = config.treefmt.build.wrapper;
          };
          trim-trailing-whitespace = {
            enable = true;
            stages = lib.mkForce [ "pre-commit" ];
          };
        };
      };
    in
    {
      checks = {
        pre-commit = preCommitCheck;
        git-cleanup =
          pkgs.runCommand "check-git-cleanup"
            {
              nativeBuildInputs = [
                pkgs.git
                pkgs.jq
              ];
            }
            ''
              ${pkgs.bash}/bin/bash ${inputs.self}/tests/git-cleanup.sh ${pkgs.local.git-cleanup}/bin/git-cleanup
              touch "$out"
            '';
        hypr-session =
          pkgs.runCommand "check-hypr-session"
            {
              nativeBuildInputs = [
                pkgs.diffutils
                pkgs.jq
              ];
            }
            ''
              ${pkgs.bash}/bin/bash ${inputs.self}/tests/hypr-session.sh
              touch "$out"
            '';
      };

      treefmt = {
        flakeCheck = false;
        projectRootFile = "flake.nix";
        programs = {
          just.enable = true;
          nixfmt.enable = true;
          prettier = {
            enable = true;
            includes = [
              "*.json"
              "*.yaml"
              "*.yml"
            ];
          };
          shfmt.enable = true;
          stylua.enable = true;
        };
        settings.formatter.fish = {
          command = "${pkgs.fish}/bin/fish_indent";
          includes = [ "*.fish" ];
        };
      };

      devShells.default = pkgs.mkShell {
        packages = preCommitCheck.enabledPackages ++ [
          config.treefmt.build.wrapper
          pkgs.just
          pkgs.jq
        ];
        inherit (preCommitCheck) shellHook;
      };
    };
}
