# Install the shared home on another laptop

The public installer builds Home Manager for your current account without
William's SSH identity or private flake inputs. It manages user configuration;
the host supplies the display manager, graphics drivers, networking and audio.
The reference configuration targets x86_64 Linux. On other Linux distributions,
graphical applications may need extra integration such as nixGL.

## Install

Use a normal account with a writable home, Git, Bash, Internet access and
[Nix](https://nixos.org/download/). Run without `sudo`; no separate Home Manager
CLI or direnv setup is needed.

```sh
git clone https://github.com/willfish/nix.git ~/.dotfiles
cd ~/.dotfiles
bash scripts/install-home --public --dry  # Build only
bash scripts/install-home --public       # Build and activate
```

`--public` skips private-access detection. If you omit it, the installer can
select owner integrations only after verified private-input access and secret
decryption. The named `william@<host>` outputs are owner configurations.

Activation manages shell, desktop and agent settings. Review the
[public home modules](../machines/public-laptop/home.nix) before installing over
a customised home. Existing unmanaged files that conflict with the managed
configuration are backed up beside the originals with a printed suffix. Keep the
backups to restore the previous setup.

Open a new shell after installation. Run `hmswitch --public` for updates
(`--dry` can be added). The wrapper remembers the checkout path; override it
with `HMSWITCH_FLAKE=/path/to/checkout`.

Private account integrations and owner Git and model credentials are omitted.
Sign in to your own Pi provider before calling a model. Set your Git identity
in writable `~/.gitconfig`; Home Manager owns `~/.config/git/config`.

## Reuse from another flake

`lib.mkHome` is public by default:

```nix
homeConfigurations.alex = dotfiles.lib.mkHome {
  username = "alex";
  homeDirectory = "/home/alex";
  system = "x86_64-linux";
};
```

Pass `modules = [ ./home.nix ];` for your additions. Set `sourceDirectory` if
the checkout is outside `~/.dotfiles`; runtime theme builds use that path.
Root-wide `nix flake show` and lock updates may fetch private inputs. Use the
public installer to build for your current identity.
