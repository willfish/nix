{ config, pkgs, ... }:

let
  # Pushes every locally built output's closure to the terminus binary cache.
  # Runs as root from nix-daemon after each build; must never fail a build.
  # The push key's forced command on terminus only accepts cache imports.
  postBuildHook = pkgs.writeShellScript "nix-post-build-cache-push" ''
    set -u

    [ -n "''${OUT_PATHS:-}" ] || exit 0
    [ "$(cat /proc/sys/kernel/hostname)" != "terminus" ] || exit 0

    key=/run/secrets/TERMINUS_CACHE_PUSH_KEY
    [ -r "$key" ] || exit 0

    target=""
    for candidate in terminus.local terminus; do
      if ${pkgs.netcat-openbsd}/bin/nc -z -w 2 "$candidate" 22 </dev/null >/dev/null 2>&1; then
        target="$candidate"
        break
      fi
    done
    [ -n "$target" ] || exit 0

    ssh_cmd=(
      ${pkgs.openssh}/bin/ssh
      -i "$key"
      -o IdentitiesOnly=yes
      -o BatchMode=yes
      -o ConnectTimeout=3
      -o StrictHostKeyChecking=yes
      -o UserKnownHostsFile=/etc/ssh/ssh_known_hosts
    )

    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT

    read -ra outputs <<< "$OUT_PATHS"
    ${config.nix.package}/bin/nix-store -qR "''${outputs[@]}" > "$work/closure" || exit 0
    "''${ssh_cmd[@]}" "william@$target" missing < "$work/closure" > "$work/delta" || exit 0
    if [ -s "$work/delta" ]; then
      # shellcheck disable=SC2046 # store paths contain no whitespace
      ${config.nix.package}/bin/nix-store --export $(cat "$work/delta") | "''${ssh_cmd[@]}" "william@$target" import || exit 0
    fi
    "''${ssh_cmd[@]}" "william@$target" root "''${outputs[@]}" || true
    exit 0
  '';
in
{
  imports = [ ./tailscale.nix ];

  system.activationScripts.usrLocal = ''
    mkdir -p /usr/local/bin
    chmod 755 /usr/local/bin
  '';

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 5;
  boot.loader.efi.canTouchEfiVariables = true;
  networking.networkmanager.enable = true;
  networking.firewall.trustedInterfaces = [ "lo" ];

  time.timeZone = "Europe/London";

  i18n.defaultLocale = "en_GB.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_GB.UTF-8";
    LC_IDENTIFICATION = "en_GB.UTF-8";
    LC_MEASUREMENT = "en_GB.UTF-8";
    LC_MONETARY = "en_GB.UTF-8";
    LC_NAME = "en_GB.UTF-8";
    LC_NUMERIC = "en_GB.UTF-8";
    LC_PAPER = "en_GB.UTF-8";
    LC_TELEPHONE = "en_GB.UTF-8";
    LC_TIME = "en_GB.UTF-8";
  };

  users.users.william = {
    isNormalUser = true;
    description = "William Fish";
    extraGroups = [ "wheel" ];
  };

  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = false;
  };

  environment.systemPackages = with pkgs; [
    neovim
    curl
    git
    home-manager
  ];
  environment.shells = with pkgs; [
    bash
    fish
  ];
  users.defaultUserShell = pkgs.fish;
  programs.fish = {
    enable = true;
    package = pkgs.fish;
  };

  # Pinned so the post-build-hook can push without interactive host-key prompts.
  programs.ssh.knownHosts = {
    terminus.publicKey = "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAeIJkoXe+1uwFtZEzns+k0vENXoDNoUL02QZmu/byYHBz1bvCD9i37cze0u3QCA7oDAZnWak8IwCG60tF+kPdt9xlQ/bi7O4p01vaTqEpFPZjHq9NidFJg0Sh1SlbBeWgNWEEgM7UbJmT9q58/apcVLOiVi0ODlCtq3MguB8N14ofS7wq6+/LgKdRJP3D//hxinSHoKeSmDGFXdStV9YfqLu6HZrConS2a2HZLv2/Dwm4BXzxU4S5sXj+jJBAUl47wbhM0gO6VCWm9Kii2TB9ZDdaGJ3M7PBt5zY7hf7HrwaPQCBFpt+rdSLIYLYsxU2Crw80vuP9aBVlg06qPDr3TT8hWrGcDDo2fYTL/FlMwf/CxSMwy+HUt7ra00kHu8nCIYQ674Q78v7IvOyKkHHEcSv4iTfO539LmkqGqfZAFGnfvprdoTcivSeTJo5bK9/W5l2HhLbpceK23KQCCBD9amu2IfLLRZcvGZpGyAnaP5iAj9tOdcF4DxR9z5x2VWo9/q4qw0B4F1Ln1tVhyW0HqHKeYXrpgXJGLctFVFYRtRLKPTUKFTUAw1fCCZNURJ4HCK/56gOqB41kmMKlI1AmaL6UiV+CQW8CsVRgeUzxxouEvleuId4UgU/MSaJdR4HofYgaJgLJY/TaSDYbKkd19YUPalIir5cJ4x8uC5hxe2Z7RYkaJNYl4cmcvxNLzbzhUklpyK+gwNOGeCC0zwxSWQXsy6LwfLGxYJ7eq7fvNAroqtIfx1W2SIqyMQzrALy9EBYN9kBsisrU7pSiTwjqauBO1PFDICSXNcwL//B1xVJpvtCAlBpEGhZ/Z+9kfX+kE6p4HdkyqC2vnvHpcNvK5/FYoj7wOVc0HwmSh1JVfDKwD4h/GfH/tfiZ91vqe2uPFVNlPeP/wmMC86yUKlEfL4SR/9k7UJn54R7eogkQBF6iTXA7xXb1G8KZFpwi0zRkYyda+C3DGRd7mfxx9NikUBxdxbTmUYcBceLKbigOcZcWtYn4P0p7cUuc3z+PrSWpUovG1S4oeJaAtR0aRawRN/Eyu6AoWoAE73vBbDXFQQE6Y11aO665x4fBOJVK/0BT5EVA/7QyqLoblnFU4z8vRtWKVGPq1wI0q7xmy187IU/GBuC1Auy5EAmiD3rJG+neuDRGhKMththNvZhFRw/qlhvSlEc/jKs+qp3ALDLJ8RI3vJz1yGx7snZidnpBUQFq6XYe6XOX5llyuUs9LrLmH8Nj1HP1y/UPg0yjrged3+WqeBuZuu0wR3Jh4tD6blD65qdkNmQOyuiQj7stywISaQSPLVkbeHJgz99Mflv8sY1Yrd69Jx/VS8wjuexNZ4qGKeV35eTzLQics3iPuFW8wb5cWD8tOMGVVDA49m97jcftQFVxEoIZxEj/zloD1EUUBroVV1Qfk/MiGa5gLHZbdDbYrmaAS2xxv7lSOlyIvN31/7/vTIQkVCJ+mBDaEze2dWkMWsNepBap4jfFErMeFwANApJPO9urMGrAjxz1jcGLECZU9cZEa117CAopwjAln+iJ1K2+MNzYh/wPT7R0mvvKSX1pON2sHxKrw8DyEw5wpAPAtoWw2tc/CUUy9wJDBx+hFZG9g/npv3/j9EITb7pLGWnA0ONm2dzuv23Z3GhDsNAseyMy8icCLQHnyeBo4gIc5pak5U9NmYQmgPQECpC4NjlJfmZYXZw9/Vey+yftYjVkTVtIQdJ94218S9+XVpwc5q05j0AFBxTzlN477hPGkvyvv1820wRzEh7ghuzyyAzOoQ/hlG2D5pHJnVMZ";
    "terminus.local".publicKey =
      "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAeIJkoXe+1uwFtZEzns+k0vENXoDNoUL02QZmu/byYHBz1bvCD9i37cze0u3QCA7oDAZnWak8IwCG60tF+kPdt9xlQ/bi7O4p01vaTqEpFPZjHq9NidFJg0Sh1SlbBeWgNWEEgM7UbJmT9q58/apcVLOiVi0ODlCtq3MguB8N14ofS7wq6+/LgKdRJP3D//hxinSHoKeSmDGFXdStV9YfqLu6HZrConS2a2HZLv2/Dwm4BXzxU4S5sXj+jJBAUl47wbhM0gO6VCWm9Kii2TB9ZDdaGJ3M7PBt5zY7hf7HrwaPQCBFpt+rdSLIYLYsxU2Crw80vuP9aBVlg06qPDr3TT8hWrGcDDo2fYTL/FlMwf/CxSMwy+HUt7ra00kHu8nCIYQ674Q78v7IvOyKkHHEcSv4iTfO539LmkqGqfZAFGnfvprdoTcivSeTJo5bK9/W5l2HhLbpceK23KQCCBD9amu2IfLLRZcvGZpGyAnaP5iAj9tOdcF4DxR9z5x2VWo9/q4qw0B4F1Ln1tVhyW0HqHKeYXrpgXJGLctFVFYRtRLKPTUKFTUAw1fCCZNURJ4HCK/56gOqB41kmMKlI1AmaL6UiV+CQW8CsVRgeUzxxouEvleuId4UgU/MSaJdR4HofYgaJgLJY/TaSDYbKkd19YUPalIir5cJ4x8uC5hxe2Z7RYkaJNYl4cmcvxNLzbzhUklpyK+gwNOGeCC0zwxSWQXsy6LwfLGxYJ7eq7fvNAroqtIfx1W2SIqyMQzrALy9EBYN9kBsisrU7pSiTwjqauBO1PFDICSXNcwL//B1xVJpvtCAlBpEGhZ/Z+9kfX+kE6p4HdkyqC2vnvHpcNvK5/FYoj7wOVc0HwmSh1JVfDKwD4h/GfH/tfiZ91vqe2uPFVNlPeP/wmMC86yUKlEfL4SR/9k7UJn54R7eogkQBF6iTXA7xXb1G8KZFpwi0zRkYyda+C3DGRd7mfxx9NikUBxdxbTmUYcBceLKbigOcZcWtYn4P0p7cUuc3z+PrSWpUovG1S4oeJaAtR0aRawRN/Eyu6AoWoAE73vBbDXFQQE6Y11aO665x4fBOJVK/0BT5EVA/7QyqLoblnFU4z8vRtWKVGPq1wI0q7xmy187IU/GBuC1Auy5EAmiD3rJG+neuDRGhKMththNvZhFRw/qlhvSlEc/jKs+qp3ALDLJ8RI3vJz1yGx7snZidnpBUQFq6XYe6XOX5llyuUs9LrLmH8Nj1HP1y/UPg0yjrged3+WqeBuZuu0wR3Jh4tD6blD65qdkNmQOyuiQj7stywISaQSPLVkbeHJgz99Mflv8sY1Yrd69Jx/VS8wjuexNZ4qGKeV35eTzLQics3iPuFW8wb5cWD8tOMGVVDA49m97jcftQFVxEoIZxEj/zloD1EUUBroVV1Qfk/MiGa5gLHZbdDbYrmaAS2xxv7lSOlyIvN31/7/vTIQkVCJ+mBDaEze2dWkMWsNepBap4jfFErMeFwANApJPO9urMGrAjxz1jcGLECZU9cZEa117CAopwjAln+iJ1K2+MNzYh/wPT7R0mvvKSX1pON2sHxKrw8DyEw5wpAPAtoWw2tc/CUUy9wJDBx+hFZG9g/npv3/j9EITb7pLGWnA0ONm2dzuv23Z3GhDsNAseyMy8icCLQHnyeBo4gIc5pak5U9NmYQmgPQECpC4NjlJfmZYXZw9/Vey+yftYjVkTVtIQdJ94218S9+XVpwc5q05j0AFBxTzlN477hPGkvyvv1820wRzEh7ghuzyyAzOoQ/hlG2D5pHJnVMZ";
  };

  services.openssh = {
    enable = true;
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
      {
        # Retained alongside mldsa44-ed25519 for clients without ML-DSA support (e.g. Apple OpenSSH 10.2).
        type = "ed25519";
        path = "/etc/ssh/ssh_host_ed25519_key";
      }
    ];
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
  };

  # graphical-desktop turns speechd on with X. Nothing on these hosts uses it.
  services.speechd.enable = false;

  services.journald.extraConfig = ''
    SystemMaxUse=500M
    MaxRetentionSec=14day
  '';

  documentation.nixos.enable = false;

  programs.nh = {
    enable = true;
    # nh 4.4.2 can otherwise remove the selected generation after a rollback.
    package = pkgs.nh.override {
      nh-unwrapped = pkgs.nh-unwrapped.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ../../packages/nh/keep-current-generation.patch ];
      });
    };
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 7d --keep 3";
    };
  };

  nix = {
    settings = {
      substituters = [
        # Terminus harmonia over PQ TLS 1.3 (tailnet-only); priority 30 beats cache.nixos.org.
        "https://terminus.taile09696.ts.net:5443"
        "https://cache.nixos.org"
        "https://cache.numtide.com"
        "https://herdr.cachix.org"
      ];
      trusted-public-keys = [
        "terminus-cache-1:qi0G59n0fBbltiVE9Udsnonnjcze2bm+iA3a5frrQUQ="
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        "herdr.cachix.org-1:3nH7IStRsS0ASfdonA0DCRR2ZrSCeWitZ7Kwew0cR4I="
      ];
      accept-flake-config = false;
      require-sigs = true;
      sandbox = true;
      trusted-users = [
        "root"
        "william"
      ];
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      min-free = 10 * 1024 * 1024 * 1024;
      max-free = 30 * 1024 * 1024 * 1024;
      post-build-hook = "${postBuildHook}";
    };
  };
}
