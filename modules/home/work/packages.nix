{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages =
    with pkgs;
    [
      valkey
      postgresql
      awscli2
      ssm-session-manager-plugin
      terraform
      terraform-docs
      terragrunt
      tflint
    ]
    ++ lib.optional config.features.desktop local.slack-themed;
}
