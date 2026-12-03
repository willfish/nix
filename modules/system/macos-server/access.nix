{ config, ... }:
{
  networking.computerName = config.networking.hostName;
  networking.localHostName = config.networking.hostName;
  services.openssh = {
    enable = true;
    extraConfig = ''
      X11Forwarding no
      KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com
      HostKey /etc/ssh/ssh_host_ed25519_key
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
