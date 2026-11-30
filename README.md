# ![dotfiles · NixOS and macOS](docs/assets/readme-mark.svg)

A Nix flake for two NixOS workstations, a NixOS NAS and a headless Mac mini.
For another user's Linux machine, start with the [public Home Manager installer](docs/public-install.md).

## Find a machine

Start at [flake.nix](flake.nix), follow [flake/machines.nix](flake/machines.nix)
to the machine's `system.nix` and `home.nix`, then follow their imports into
[shared modules](modules/). System and Home Manager are separate flake outputs.

| Machine | System | Home |
| --- | --- | --- |
| Andromeda, Thelio Major Threadripper workstation | [andromeda](machines/andromeda/system.nix) (NixOS) | [`william@andromeda`](machines/andromeda/home.nix) |
| Foundation, Framework 13 AMD laptop | [foundation](machines/foundation/system.nix) (NixOS) | [`william@foundation`](machines/foundation/home.nix) |
| Terminus, Beelink NAS | [terminus](machines/terminus/system.nix) (NixOS) | [`william@terminus`](machines/terminus/home.nix) |
| Relay, Apple Silicon Mac mini | [relay](machines/relay/system.nix) (nix-darwin) | [`william@relay`](machines/relay/home.nix) |

- [flake/](flake/) wires the outputs, `pkgs.local` overlay and development shell.
- [modules/](modules/) holds reusable system and home features. Owner-only home
  integrations enter through [owner.nix](modules/home/owner.nix). The public
  [`laptop` home](machines/public-laptop/home.nix) shares modules without the owner integrations.
- [programs/](programs/README.md) holds owned tools and their builds; [packages/](packages/)
  holds upstream package definitions. [home/config/](home/config/) holds static
  config, scripts and [shared agent rules and skills](home/config/llm/).

## Operate a machine

- [NixOS host operations](docs/nixos-host-operations.md): build, switch, roll back,
  check Terminus disks, or update inputs and dependency hashes.
- [Relay operations](docs/headless-darwin.md): deploy or recover the paired
  system and home, and prepare Inkling.
- [Terminus radio archive](machines/terminus/radio-archive/README.md): refresh
  audio and playlists.

## Change the flake

Follow [AGENTS.md](AGENTS.md). Run `direnv exec . nix fmt -- --ci` and build
the affected outputs. Commit hooks and pushes do not build host configurations.
