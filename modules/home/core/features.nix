{ lib, ... }:
{
  options = {
    machine = {
      name = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Name of the machine receiving this home configuration.";
      };
      localModelProvider = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.enum [
            "andromeda"
            "relay"
          ]
        );
        default = null;
        description = "Model provider served on this machine's loopback interface.";
      };
    };

    theme.default = lib.mkOption {
      type = lib.types.str;
      default = "rose-pine";
      description = "Default palette before any saved selection.";
    };

    features =
      lib.genAttrs [
        "accounting"
        "desktop"
        "development"
        "documents"
        "email"
        "headlessBrowser"
        "hermes"
        "knowledgeBase"
        "nas"
        "personal"
        "promptCapture"
        "telegram"
        "visibleBrowser"
        "work"
      ] (feature: lib.mkEnableOption "shared integration for ${feature}")
      // {
        networkCapture = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install interactive network capture and traffic inspection tools on Linux.";
        };
      };
  };
}
