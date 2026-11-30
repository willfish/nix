#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "usage: totp-sops-import <NAME> [base32-seed-file|-]" >&2
  echo "  Stores seed as TOTP_<NAME>_SECRET in ~/Repositories/nix-config/secrets/env.yaml" >&2
  echo "  Seed via arg file, stdin (-), or interactive prompt (hidden)." >&2
  echo "  Never prints the seed. Validates with oathtool before writing." >&2
  exit 64
fi

name="$1"
case "$name" in
*[!A-Za-z0-9_]* | "")
  echo "NAME must be [A-Za-z0-9_]+" >&2
  exit 64
  ;;
esac
key="TOTP_${name}_SECRET"
src="${2:-}"

if [ -z "$src" ]; then
  if [ -t 0 ]; then
    echo -n "Paste base32 TOTP seed for $name (input hidden): " >&2
    stty -echo
    IFS= read -r seed
    stty echo
    echo >&2
  else
    seed="$(cat)"
  fi
elif [ "$src" = "-" ]; then
  seed="$(cat)"
else
  seed="$(cat -- "$src")"
fi

seed="$(printf '%s' "$seed" | tr -d '[:space:]\"')"
if [ -z "$seed" ]; then
  echo "totp-sops-import: empty seed" >&2
  exit 66
fi

# Validate without printing seed: oathtool fails on bad base32.
if ! code="$(printf '%s\n' "$seed" | oathtool --totp -b - 2>/dev/null)"; then
  echo "totp-sops-import: seed rejected by oathtool (not valid base32 TOTP?)" >&2
  exit 65
fi
if ! printf '%s' "$code" | grep -Eq '^[0-9]{6,8}$'; then
  echo "totp-sops-import: unexpected oathtool output shape" >&2
  exit 65
fi

config_root="${NIX_CONFIG_ROOT:-$HOME/Repositories/nix-config}"
env_yaml="${DOTFILES_SECRETS_ENV:-$config_root/secrets/env.yaml}"
if [ ! -f "$env_yaml" ]; then
  echo "totp-sops-import: missing $env_yaml" >&2
  exit 66
fi
export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"

printf '%s' "$seed" | jq -Rs . | sops set --value-stdin "$env_yaml" "[\"$key\"]"
# wipe shell var
seed=""

echo "totp-sops-import: stored $key in env.yaml (seed not shown)"
echo "next:"
echo "  1. Add $key to the appropriate group in $config_root/secret-groups.json"
echo "  2. Commit and push the private configuration"
echo "  3. In ~/.dotfiles: direnv exec . nix flake update nix-config, then build and hmswitch"
echo "  4. totp-from-sops $name   # should print a 6-digit code"
echo "  5. Confirm the code matches Authy/phone for that account, then drop Authy for it"
