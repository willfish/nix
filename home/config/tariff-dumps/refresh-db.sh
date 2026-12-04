# shellcheck shell=bash
# Restore a production tariff dump from Terminus into a local database.

dir=tariff-dumps

usage() {
  echo "Usage: refresh_db [database] [YYYY-MM-DD]"
  echo "Restores the newest dump on Terminus, or the dump for the given date."
  echo "The default database is tariff_development."
}

case "${1:-}" in
-h | --help)
  usage
  exit 0
  ;;
esac

# Two restores at once drop each other's tables, so run one at a time.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/refresh_db.lock"
if ! flock -n 9; then
  echo "Another refresh_db is running. Wait for it to finish." >&2
  exit 1
fi

db=${1:-tariff_development}
day=${2:-}
file=$dir/latest.sql.gz
if [ -n "$day" ]; then
  if ! [[ $day =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    usage >&2
    exit 2
  fi
  file=$dir/tariff-merged-production-$day.sql.gz
fi

# The backend dev shell sets PGHOST, with one server for each worktree.
# Elsewhere, use the server of the main backend checkout.
export PGHOST=${PGHOST:-$HOME/Repositories/hmrc/trade-tariff-backend/.nix/postgres}
if ! pg_isready -q; then
  echo "Postgres is not running at $PGHOST. Start it with pg-start in the backend checkout." >&2
  exit 1
fi

remote() {
  terminus_ssh "$host" "$@"
}

host=$(terminus_host)
if ! path=$(remote "readlink -e $file"); then
  echo "Could not find a dump at $host:$file." >&2
  exit 1
fi

if ! psql -X -q -d "$db" -c 'select 1' >/dev/null 2>&1; then
  createdb "$db"
fi

# The dump drops each object before it creates it again. On a new database the
# drops report errors, as they did with the old download.
echo "Restoring ${path##*/} into $db at $PGHOST."
remote "cat $path" | gunzip | psql -X -q -d "$db"
echo "Restored ${path##*/} into $db."
