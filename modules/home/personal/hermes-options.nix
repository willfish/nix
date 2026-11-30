{ config, lib, ... }:
{
  # The pinned private module sets declarationFile and the model module sets qwenOverlay.
  options.dotfiles.hermes = {
    declarationFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Runtime path of the SOPS-decrypted private Hermes declaration.";
    };

    qwenOverlay = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Non-secret local-model settings applied before writing the declared Qwen profile.";
    };
  };

  config.assertions = [
    {
      assertion =
        !config.features.hermes
        || (config.features.telegram && config.features.accounting && config.features.headlessBrowser);
      message = "Hermes automation requires Telegram, accounting and headless browser features.";
    }
  ];
}
