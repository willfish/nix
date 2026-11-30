#!/usr/bin/env bash
set -euo pipefail

# The Nix package substitutes store paths for these two operations.
wtclean=wtclean
prune_git=git

git fetch --prune origin
default_ref="$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null || true)"
if [[ "$default_ref" != refs/remotes/origin/* ]] || ! git show-ref --verify --quiet "$default_ref"; then
  echo "git-cleanup: origin default branch is unknown or missing; no cleanup performed" >&2
  exit 1
fi
default="${default_ref#refs/remotes/origin/}"
current_root="$(git rev-parse --show-toplevel)"
git pull --ff-only

# HMRC requires verified PR state, not a matching commit subject.
# Fish may have navigated to a linked default-branch checkout.
primary_root="$(git rev-parse --path-format=absolute --git-common-dir)"
primary_root="${primary_root%/.git}"
if "$wtclean" --check-repo "$primary_root"; then
  exec "$wtclean" --yes --repo "$primary_root"
fi

# Prune administrative records only. A missing checkout may still be
# unpublished, so this raw prune must not delete its service state.
"$prune_git" worktree prune

subjects_file="$(mktemp)"
trap 'rm -f "$subjects_file"' EXIT
git log "$default_ref" --format=%s | sed -E 's/ \(#[0-9]+\)$//' | sort -u >"$subjects_file"

subject_on_default() {
  local subject="$1"
  subject="$(printf '%s\n' "$subject" | sed -E 's/ \(#[0-9]+\)$//')"
  [ -n "$subject" ] || return 1
  grep -qxF -e "$subject" "$subjects_file"
}

# Landed means every commit not in the default branch has the same
# normalized subject as a default-branch commit. That covers a real merge
# and a squash whose hashes are no longer ancestors.
history_landed() {
  local rev="$1" subject
  while IFS= read -r subject || [ -n "$subject" ]; do
    subject_on_default "$subject" || return 1
  done < <(git log --format=%s "$rev" --not "$default_ref")
}

no_live_upstream() {
  local branch="$1" upstream
  [ -n "$branch" ] || return 0
  upstream="$(git for-each-ref --format='%(upstream)' "refs/heads/$branch")" || return 1
  case "$upstream" in
  refs/remotes/origin/*)
    if git show-ref --verify --quiet "$upstream"; then
      return 1
    fi
    ;;
  esac
  return 0
}

commits_only_here() {
  local rev="$1" branch="$2" obj name
  local -a excludes=()
  while IFS=' ' read -r obj name; do
    [ -n "$obj" ] || continue
    if [ -n "$branch" ] && [ "$name" = "refs/heads/$branch" ]; then
      continue
    fi
    excludes+=("$obj")
  done < <(git for-each-ref --format='%(objectname) %(refname)' refs/heads refs/remotes refs/tags)
  excludes+=("$default_ref")
  git rev-list --count "$rev" --not "${excludes[@]}"
}

checkout_landed() {
  local rev="$1" branch="$2"
  [ -z "$branch" ] || [ "$branch" != "$default" ] || return 1
  no_live_upstream "$branch" || return 1
  if history_landed "$rev"; then
    return 0
  fi
  # A detached or duplicate checkout can go when its tip message is already
  # on the default branch and another ref still holds the old history.
  subject_on_default "$(git log -1 --format=%s "$rev")" || return 1
  [ "$(commits_only_here "$rev" "$branch")" -eq 0 ]
}

# Only query the origin repository, never gh's inferred parent/fork.
github_repo=""
origin_url="$(git remote get-url origin)"
case "$origin_url" in
git@github.com:*) github_repo="${origin_url#git@github.com:}" ;;
https://github.com/*) github_repo="${origin_url#https://github.com/}" ;;
ssh://git@github.com/*) github_repo="${origin_url#ssh://git@github.com/}" ;;
esac
github_repo="${github_repo%.git}"
if [[ ! "$github_repo" =~ ^[[:alnum:]_.-]+/[[:alnum:]_.-]+$ ]]; then
  github_repo=""
fi
closed_branches=()

closed_pr_at_tip() {
  local branch="$1" rev="$2" prs
  [ -n "$github_repo" ] && [ -n "$branch" ] || return 1
  command -v gh >/dev/null && command -v jq >/dev/null || return 1
  if ! prs="$(gh pr list --repo "$github_repo" --head "$branch" \
    --state all --limit 100 \
    --json number,state,headRefName,headRefOid,isCrossRepository,baseRefName 2>/dev/null)"; then
    echo "GitHub lookup failed for $branch; retaining its worktree" >&2
    return 1
  fi
  # A full page is ambiguous. An open PR on a reused branch vetoes cleanup.
  # Require one same-repository closed PR targeting the default branch,
  # with exactly the commit checked out locally. CLOSED excludes MERGED.
  printf '%s' "$prs" | jq -er --arg branch "$branch" --arg rev "$rev" \
    --arg base "$default" '
    select(type == "array" and length < 100)
    | select(all(.[]; .state != "OPEN"))
    | map(select(.state == "CLOSED" and .headRefName == $branch
      and .headRefOid == $rev and .isCrossRepository == false
      and .baseRefName == $base))
    | select(length == 1) | .[0].number
    | select(type == "number" and . > 0 and floor == .)
  ' 2>/dev/null
}

blocking_dirt() {
  local wt="$1" line code path
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    code="${line:0:2}"
    path="${line:3}"
    case "$code" in
    '!!') ;;
    '??')
      case "$path" in
      .envrc | */.envrc) ;;
      *) return 0 ;;
      esac
      ;;
    ' D' | 'D ')
      git -C "$wt" ls-files -v -- "$path" | grep -q '^[HS]' || return 0
      ;;
    *)
      return 0
      ;;
    esac
  done < <(git -C "$wt" status --porcelain --untracked-files=all --ignored)
  return 1
}

remove_if_safe() {
  local wt="$1" rev="$2" branch="$3" label="$3" closed_pr="" dirt
  [ "$wt" != "$current_root" ] && [ -d "$wt" ] || return 0
  [ "$branch" != "$default" ] || return 0
  if ! checkout_landed "$rev" "$branch"; then
    if ! closed_pr="$(closed_pr_at_tip "$branch" "$rev")"; then
      echo "Kept worktree: $wt (not eligible for landed cleanup; no verified closed PR at this tip)"
      return 0
    fi
    # Unlike landed-history cleanup, this path must not discard even
    # tracked deletions. Failed status reads also retain the checkout.
    if ! dirt="$(git -C "$wt" status --porcelain --untracked-files=all)"; then
      echo "Kept worktree: $wt (could not check local changes)" >&2
      return 0
    fi
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      case "$line" in
      '?? .envrc' | '?? '*/.envrc) ;;
      *)
        echo "Kept worktree: $wt (local changes)"
        return 0
        ;;
      esac
    done <<<"$dirt"
    if [ "$(git -C "$wt" symbolic-ref HEAD 2>/dev/null)" != "refs/heads/$branch" ] ||
      [ "$(git -C "$wt" rev-parse HEAD)" != "$rev" ]; then
      echo "Kept worktree: $wt (checkout changed during cleanup)"
      return 0
    fi
  fi
  if blocking_dirt "$wt"; then
    echo "Kept worktree: $wt (local changes)"
    return 0
  fi
  [ -n "$label" ] || label="detached"

  # Git refuses untracked files even when they are the only local state.
  # Remove only disposable .envrc files, so closed-PR removal stays unforced.
  while IFS= read -r -d "" path; do
    case "$path" in
    .envrc | */.envrc) rm -f -- "$wt/$path" || return 1 ;;
    esac
  done < <(git -C "$wt" ls-files --others --exclude-standard -z)

  if [ -n "$closed_pr" ]; then
    # Never force closed-PR removal. Git rechecks dirt and locks, and the
    # local branch retains the unmerged commits even after the checkout goes.
    if git worktree remove "$wt"; then
      closed_branches+=("$branch")
      echo "Removed worktree: $wt (closed PR #$closed_pr); retained branch $branch"
    else
      echo "Could not remove worktree $wt; retained its branch and remaining state" >&2
      return 1
    fi
    return 0
  fi

  # Force only after the dirt filter. Git otherwise keeps assume-unchanged
  # deletions and generated ignored files, which are not local work.
  if git worktree remove "$wt" || git worktree remove --force "$wt"; then
    echo "Removed worktree: $wt ($label)"
    if [ -n "$branch" ]; then
      if history_landed "refs/heads/$branch"; then
        git branch -D "$branch" || echo "Branch $branch retained by Git"
      else
        echo "Branch $branch retained; its history is not on $default"
      fi
    fi
  else
    echo "Could not remove worktree $wt; retained remaining state" >&2
    return 1
  fi
}

wt="" rev="" branch="" locked=0
while IFS= read -r -d "" field; do
  case "$field" in
  worktree\ *) wt="${field#worktree }" ;;
  HEAD\ *) rev="${field#HEAD }" ;;
  branch\ refs/heads/*) branch="${field#branch refs/heads/}" ;;
  detached) branch="" ;;
  locked | locked\ *) locked=1 ;;
  "")
    if [ "$locked" -eq 0 ] && [ -n "$rev" ]; then
      remove_if_safe "$wt" "$rev" "$branch"
    elif [ "$locked" -ne 0 ]; then
      echo "Kept worktree: $wt (locked)"
    fi
    wt="" rev="" branch="" locked=0
    ;;
  esac
done < <(git worktree list --porcelain -z)

# Same landing rule for branches with no checkout. Git still refuses to
# delete a branch that a retained worktree has checked out.
while IFS= read -r branch; do
  [ "$branch" = "$default" ] && continue
  for closed_branch in "${closed_branches[@]}"; do
    [ "$branch" != "$closed_branch" ] || continue 2
  done
  no_live_upstream "$branch" || continue
  history_landed "refs/heads/$branch" || continue
  git branch -D "$branch" 2>/dev/null || true
done < <(git for-each-ref --format='%(refname:short)' refs/heads)
