# shellcheck shell=bash
# SSH to Terminus on the home network. Tailscale SSH on Terminus cannot present
# the pinned ML-DSA host key, so the Tailscale name is not used. Each name must
# present the key pinned for terminus, so a fallback cannot reach another host.

terminus_ssh() {
  ssh -o BatchMode=yes -o ConnectTimeout=10 -o HostKeyAlias=terminus "$@"
}

# Print the first name that answers. TARIFF_DUMPS_HOST can list other names.
terminus_host() {
  local names name
  read -r -a names <<<"${TARIFF_DUMPS_HOST:-terminus.local terminus.fritz.box}"
  for name in "${names[@]}"; do
    if terminus_ssh -n "$name" true 2>/dev/null; then
      echo "$name"
      return 0
    fi
  done
  echo "Terminus did not answer as ${names[*]}." >&2
  return 1
}
