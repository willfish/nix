#!/usr/bin/env bash
set -euo pipefail

# Read a base32 seed named TOTP_<NAME>_SECRET. With no name, select an account.
secrets_dir="${SOPS_NIX_SECRETS_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/sops-nix/secrets}"
if [ "$#" -lt 1 ]; then
  accounts=()
  for candidate in "$secrets_dir"/TOTP_*_SECRET; do
    [ -r "$candidate" ] || continue
    account="${candidate##*/TOTP_}"
    accounts+=("${account%_SECRET}")
  done
  if [ "${#accounts[@]}" -eq 0 ]; then
    echo "totp-from-sops: no readable TOTP_*_SECRET files in $secrets_dir" >&2
    exit 66
  fi
  target="$(printf '%s\n' "${accounts[@]}" | fzf --prompt='TOTP account> ')" || exit $?
  [ -n "$target" ] || exit 130
else
  target="$1"
  shift
fi

digits=6
period=30
while [ "$#" -gt 0 ]; do
  case "$1" in
  --digits)
    digits="$2"
    shift 2
    ;;
  --period)
    period="$2"
    shift 2
    ;;
  *)
    echo "unknown arg: $1" >&2
    exit 64
    ;;
  esac
done

if [ -f "$target" ]; then
  secret_file="$target"
elif [ -f "$secrets_dir/$target" ]; then
  secret_file="$secrets_dir/$target"
elif [ -f "$secrets_dir/TOTP_${target}_SECRET" ]; then
  secret_file="$secrets_dir/TOTP_${target}_SECRET"
else
  echo "totp-from-sops: secret not found for '$target'" >&2
  echo "expected: $secrets_dir/TOTP_${target}_SECRET (or a readable file path)" >&2
  echo "import with: totp-sops-import $target" >&2
  exit 66
fi

if [ ! -r "$secret_file" ]; then
  echo "totp-from-sops: not readable: $secret_file" >&2
  exit 66
fi

seed="$(tr -d '[:space:]\"' <"$secret_file")"
if [ -z "$seed" ]; then
  echo "totp-from-sops: empty seed in $secret_file" >&2
  exit 66
fi

# Pass the seed on stdin so it never appears in process arguments.
printf '%s\n' "$seed" | oathtool --totp -b -d "$digits" -s "$period" -
