{ config, ... }:
{
  networking.computerName = config.networking.hostName;
  networking.localHostName = config.networking.hostName;
  services.openssh = {
    enable = true;
    hostKeys = [
      {
        type = "ed25519";
        path = "/etc/ssh/ssh_host_ed25519_key";
      }
    ];
    extraConfig = ''
      X11Forwarding no
      KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com
    '';
  };
  # Keep existing authorized_keys, password policy and sudo authorization.
  # No SrvOS AuthorizedKeysFile=none or broad Nix trusted-users setting.
  security.pam.services.sudo_local.touchIdAuth = false;
  system.defaults.loginwindow = {
    GuestEnabled = false;
    autoLoginUser = null;
  };
}
