{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.privateConfig) llm;
  agentSkillRoot = ".agents/skills";
in
{
  coding.harness = {
    forceFiles = true;
    skillOverlay = { inherit (llm) root catalog capabilities; };
  };

  home.activation.migrateAgentSkillDirectories =
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
      ''
        for skill in ${
          lib.concatMapStringsSep " " lib.escapeShellArg config.coding.harness.managedSkillDirectories
        }; do
          skillPath="$HOME/${agentSkillRoot}/$skill"
          if [ ! -d "$skillPath" ] || [ -L "$skillPath" ]; then
            continue
          fi

          unexpectedFile="$(${pkgs.findutils}/bin/find "$skillPath" ! -type d ! -type l -print -quit)"
          if [ -n "$unexpectedFile" ]; then
            echo "Refusing to replace skill directory containing an unmanaged file: $unexpectedFile" >&2
            exit 1
          fi

          unsafeLink=""
          while IFS= read -r -d "" linkPath; do
            case "$(${pkgs.coreutils}/bin/readlink "$linkPath")" in
              /nix/store/*-home-manager-files/${agentSkillRoot}/"$skill"/*) ;;
              *)
                unsafeLink="$linkPath"
                break
                ;;
            esac
          done < <(${pkgs.findutils}/bin/find "$skillPath" -type l -print0)

          if [ -n "$unsafeLink" ]; then
            echo "Refusing to replace skill directory containing an unmanaged link: $unsafeLink" >&2
            exit 1
          fi

          ${pkgs.coreutils}/bin/rm -r -- "$skillPath"
        done
      '';
}
