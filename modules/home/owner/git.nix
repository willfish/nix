{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.git = {
    signing = {
      key = "BC6DED9479D436F5";
      signByDefault = true;
    };
    settings.user = {
      name = "William Fish";
      email = "william.michael.fish@gmail.com";
    };
  };

  # gcr-ssh-agent starts empty after reboot. ssh-add loads the default key.
  systemd.user.services.ssh-add-default = lib.mkIf config.features.desktop {
    Unit = {
      Description = "Load the default SSH key into the session agent";
      After = [ "gcr-ssh-agent.socket" ];
      Wants = [ "gcr-ssh-agent.socket" ];
      ConditionPathExists = "/etc/systemd/user/gcr-ssh-agent.socket";
    };
    Install.WantedBy = [ "default.target" ];
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = [ "SSH_AUTH_SOCK=%t/gcr/ssh" ];
      ExecStart = "${pkgs.openssh}/bin/ssh-add";
    };
  };
}
