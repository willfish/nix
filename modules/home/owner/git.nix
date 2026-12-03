{
  config,
  lib,
  pkgs,
  ...
}:
let
  pqKex = "mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com";
  gitSigningPubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIF0AGgl9mfDF9zjMB5gDKIQ8iZuW96QlwdAInGCjZSLC william-git-signing";
in
{
  programs.git = {
    signing = {
      format = "ssh";
      key = "${config.home.homeDirectory}/.ssh/id_ed25519_git_signing.pub";
      signByDefault = true;
    };
    settings = {
      user = {
        name = "William Fish";
        email = "william.michael.fish@gmail.com";
      };
      gpg.ssh.allowedSignersFile = "${config.home.homeDirectory}/.config/git/allowed_signers";
    };
  };

  home.file.".config/git/allowed_signers".text = ''
    william.michael.fish@gmail.com ${gitSigningPubKey}
  '';

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = lib.optionals pkgs.stdenv.isDarwin [
      "${config.home.homeDirectory}/.colima/ssh_config"
    ];
    settings = {
      "andromeda andromeda.* foundation foundation.* terminus terminus.*" = {
        IdentityFile = "~/.ssh/id_mldsa44_ed25519";
        IdentitiesOnly = true;
        KexAlgorithms = pqKex;
        HostKeyAlgorithms = "ssh-mldsa44-ed25519,ssh-ed25519";
      };
      "relay relay.*" = {
        IdentityFile = "~/.ssh/id_ed25519";
        IdentitiesOnly = true;
        KexAlgorithms = pqKex;
        HostKeyAlgorithms = "ssh-ed25519";
      };
      "github.com" = {
        IdentityFile = "~/.ssh/id_ed25519";
        IdentitiesOnly = true;
        KexAlgorithms = pqKex;
      };
      "*" = {
        KexAlgorithms = "${pqKex},curve25519-sha256";
      };
    };
  };

  # gcr-ssh-agent starts empty after reboot. ssh-add loads the fleet PQ and GitHub keys.
  systemd.user.services.ssh-add-default = lib.mkIf config.features.desktop {
    Unit = {
      Description = "Load default SSH keys into the session agent";
      After = [ "gcr-ssh-agent.socket" ];
      Wants = [ "gcr-ssh-agent.socket" ];
      ConditionPathExists = "/etc/systemd/user/gcr-ssh-agent.socket";
    };
    Install.WantedBy = [ "default.target" ];
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      Environment = [ "SSH_AUTH_SOCK=%t/gcr/ssh" ];
      ExecStart = "${pkgs.openssh}/bin/ssh-add ${config.home.homeDirectory}/.ssh/id_mldsa44_ed25519 ${config.home.homeDirectory}/.ssh/id_ed25519";
    };
  };
}
