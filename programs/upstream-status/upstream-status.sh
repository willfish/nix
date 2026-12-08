#!/usr/bin/env bash
# Report pinned upstreams that trail their repositories. Read-only: it never
# edits flake.lock or package files.
set -euo pipefail

usage() {
  cat <<'USAGE'
usage: upstream-status [--check] [FLAKE_DIR]

Compare the Git revisions and MCP releases in FLAKE_DIR/flake.lock with their
upstreams. FLAKE_DIR defaults to the current directory.

  --check   Exit 1 when any reported upstream is behind.
  -h        Show this message.

Set GITHUB_TOKEN to raise the GitHub API rate limit. Without it, a run uses
about thirty unauthenticated requests.
USAGE
}

check=false
flake_dir=.
for arg in "$@"; do
  case $arg in
  --check) check=true ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*)
    usage >&2
    exit 2
    ;;
  *) flake_dir=$arg ;;
  esac
done

flake_dir=$(cd "$flake_dir" && pwd)
lock=$flake_dir/flake.lock
if [[ ! -f $lock ]]; then
  echo "upstream-status: no flake.lock in $flake_dir" >&2
  exit 2
fi

token=${GITHUB_TOKEN:-}
if [[ -z $token ]] && command -v gh >/dev/null 2>&1; then
  token=$(gh auth token 2>/dev/null || true)
fi

api() {
  local path=$1
  if [[ -n $token ]]; then
    curl -LfsS -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer $token" "https://api.github.com$path"
  else
    curl -LfsS -H "Accept: application/vnd.github+json" "https://api.github.com$path"
  fi
}

latest_release() {
  local owner=$1 repo=$2
  api "/repos/$owner/$repo/releases/latest" 2>/dev/null | jq -r '.tag_name // empty' 2>/dev/null || true
}

release_commit() {
  local owner=$1 repo=$2 tag=$3
  api "/repos/$owner/$repo/commits/$tag" 2>/dev/null | jq -r '.sha // empty' 2>/dev/null || true
}

head_commit() {
  local owner=$1 repo=$2
  api "/repos/$owner/$repo/commits?per_page=1" 2>/dev/null |
    jq -r '.[0] | "\(.sha) \(.commit.committer.date)"' 2>/dev/null || true
}

fmt_date() {
  local epoch=$1
  if [[ $epoch =~ ^[0-9]+$ ]] && ((epoch > 0)); then
    date -u -d "@$epoch" +%F
  else
    echo "-"
  fi
}

behind=0
printf '%-30s %-10s %-11s %-40s %s\n' INPUT PINNED DATE UPSTREAM RELEASE
while IFS=$'\t' read -r name owner repo rev lastmod; do
  read -r head head_date <<<"$(head_commit "$owner" "$repo")" || true
  release=$(latest_release "$owner" "$repo")
  if [[ $name == hermes-agent || $name == agent-browser-source || $name == hex ]]; then
    # These follow upstream release tags through explicit pins in flake.nix,
    # so a newer HEAD is expected; compare against the latest release instead.
    release_sha=$(release_commit "$owner" "$repo" "${release:-HEAD}")
    if [[ -z $release_sha ]]; then
      state='unavailable'
    elif [[ $release_sha == "$rev" ]]; then
      state="release current ${release:--}"
    else
      state="release behind ${release:--}"
      behind=$((behind + 1))
    fi
  elif [[ -z $head ]]; then
    state='unavailable'
  elif [[ $head == "$rev" ]]; then
    state='current'
  else
    state="behind ${head:0:10} ${head_date:0:10}"
    behind=$((behind + 1))
  fi
  printf '%-30s %-10s %-11s %-40s %s\n' \
    "$name" "${rev:0:10}" "$(fmt_date "$lastmod")" "$state" "${release:--}"
done < <(
  jq -r '
    . as $lock
    | $lock.nodes.root.inputs | to_entries[]
    | .key as $name
    | (if (.value | type) == "string" then $lock.nodes[.value].locked else .value end) as $locked
    | select($locked != null and $locked.type == "github")
    | select(($name | test("(^|-)source$")) or $name == "hermes-agent" or $name == "hex" or $name == "omarchy" or $name == "omarchy-local-ai")
    | [$name, $locked.owner, $locked.repo, $locked.rev, ($locked.lastModified // 0)]
    | @tsv
  ' "$lock"
)

echo
printf '%-30s %-10s %-18s %s\n' PACKAGE PINNED LATEST SOURCE
report_package() {
  local label=$1 pinned=$2 latest=$3 source=$4
  local state=current
  if [[ $latest == manual ]]; then
    state=manual
  elif [[ -z $latest ]]; then
    state=unavailable
  elif [[ $pinned != "$latest" ]]; then
    state="behind $latest"
    behind=$((behind + 1))
  fi
  printf '%-30s %-10s %-18s %s\n' "$label" "${pinned:--}" "$state" "$source"
}

npm_latest() {
  local pkg=$1
  curl -LfsS "https://registry.npmjs.org/$pkg/latest" 2>/dev/null | jq -r '.version // empty' 2>/dev/null || true
}

pypi_latest() {
  local pkg=$1
  curl -LfsS "https://pypi.org/pypi/$pkg/json" 2>/dev/null | jq -r '.info.version // empty' 2>/dev/null || true
}

nix_first_match() {
  local file=$1 regex=$2
  sed -nE "s|$regex|\1|p" "$file" | head -n 1
}

report_package brave-search-mcp-server \
  "$(jq -r '.version' "$flake_dir/packages/mcp/brave-search-mcp-package.json")" \
  "$(npm_latest '@brave%2fbrave-search-mcp-server')" \
  npm:@brave/brave-search-mcp-server

report_package opencode-agy-acp \
  "$(nix_first_match "$flake_dir/packages/opencode/agy-acp.nix" '^[[:space:]]*version = "([^"]+)";.*')" \
  "$(npm_latest 'agy-acp-opencode-provider')" \
  npm:agy-acp-opencode-provider

report_package pi-agy-acp \
  "$(nix_first_match "$flake_dir/packages/pi/agy-acp.nix" '^[[:space:]]*version = "([^"]+)";.*')" \
  "$(npm_latest 'pi-agy-acp')" \
  npm:pi-agy-acp

report_package agy-acp-ai-sdk-provider \
  "$(nix_first_match "$flake_dir/packages/opencode/agy-acp.nix" '.*@ai-sdk/provider/-/provider-([0-9.]+)\.tgz.*')" \
  "$(npm_latest '@ai-sdk%2fprovider')" \
  npm:@ai-sdk/provider

report_package telegram-mcp-telethon \
  "$(nix_first_match "$flake_dir/packages/mcp/telegram-mcp.nix" '^[[:space:]]*version = "([0-9.]+)";.*')" \
  "$(pypi_latest 'telethon')" \
  pypi:telethon

report_package antigravity-cli \
  "$(nix_first_match "$flake_dir/packages/antigravity-cli/default.nix" '^[[:space:]]*version = "([^"]+)";.*')" \
  manual \
  gcs:antigravity-cli

if [[ $check == true ]] && ((behind > 0)); then
  exit 1
fi
