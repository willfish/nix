# shellcheck shell=bash
# Copy the newest production tariff dump to Terminus and keep the newest few.

# Over Tailscale, Terminus answers with Tailscale SSH, which cannot present the
# pinned ML-DSA host key. Use the LAN name until that changes.
host=${TARIFF_DUMPS_HOST:-terminus.local}
dir=tariff-dumps
keep=5
account_id=382373577178
role=TariffReadOnlyAccess
bucket=trade-tariff-database-backups-$account_id
key=tariff-merged-production.sql.gz

# Terminus logs in with fish, so remote scripts run through bash -s.
remote() {
  ssh -o BatchMode=yes -o ConnectTimeout=15 "$host" "$@"
}

# Reach Terminus before AWS, so an off-network run makes no portal call.
existing=$(
  remote bash -s -- "$dir" <<'EOF'
set -eu
install -d -m 0700 "$1"
cd "$1"
find . -maxdepth 1 -name '.*.partial' -mmin +720 -delete
for f in tariff-merged-production-*.sql.gz; do
  [ -f "$f" ] && printf '%s %s\n' "$f" "$(stat -c %s "$f")"
done
true
EOF
)

# Call the portal service directly. It reuses the Brave session, or signs in
# from sops, and writes a private env file. Its replies hold no secret values.
request=$(jq -cn --arg account "$account_id" --arg role "$role" '{
  jsonrpc: "2.0", id: 1, method: "tools/call",
  params: {name: "export_credentials", arguments: {account_id: $account, role_name: $role}}
}')
reply=$(printf '%s\n' "$request" | "$HOME/.local/bin/mcp-aws-access-portal")
if [ -z "$reply" ] || [ "$(jq -r '.result.isError' <<<"$reply")" != false ]; then
  echo "AWS credential export failed: $(jq -r '.result.content[0].text // .error.message // empty' <<<"$reply")" >&2
  exit 1
fi
env_file=$(jq -r '.result.content[0].text' <<<"$reply" | sed -n 's/^source //p')
env_file=${env_file#\'}
env_file=${env_file%\'}
# shellcheck source=/dev/null
. "$env_file"

meta=$(aws s3api head-object --bucket "$bucket" --key "$key" \
  --query '[LastModified, ContentLength]' --output text)
read -r modified size <<<"$meta"
name=tariff-merged-production-${modified:0:10}.sql.gz

if grep -qxF "$name $size" <<<"$existing"; then
  echo "Terminus already has $name ($size bytes)."
  exit 0
fi

partial=.$name.$HOSTNAME.partial
echo "Copying $name ($size bytes) to $host:$dir."
aws s3 cp --only-show-errors "s3://$bucket/$key" - | remote "cat > $dir/$partial"

remote bash -s -- "$dir" "$partial" "$name" "$size" "$keep" <<'EOF'
set -eu
cd "$1"
got=$(stat -c %s "$2")
if [ "$got" != "$4" ]; then
  rm -f "$2"
  echo "The copy has $got bytes, not $4. It was discarded." >&2
  exit 1
fi
mv -f "$2" "$3"
ln -sfn "$3" latest.sql.gz
printf '%s\n' tariff-merged-production-*.sql.gz | sort | head -n -"$5" | xargs -r rm -f --
EOF
echo "Copied $name. Terminus keeps the newest $keep dumps."
