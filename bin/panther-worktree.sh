#!/bin/bash
# Panther worktrees: the only way to create, list and remove git worktrees.
#
#   panther-worktree.sh new <repo> <name> [goal...]   create .panther.<repo>.<name> beside the repo
#   panther-worktree.sh list                          every Panther worktree on this computer
#   panther-worktree.sh done <repo> <name> [--force]  remove a finished worktree, its branch and copies
#   panther-worktree.sh clear [--confirm] [--force]   remove every Panther worktree (dry run without --confirm)
#   panther-worktree.sh stale [days]                  worktrees older than <days> (default 7)
#
# <repo> is a repository name in ~/development or a path to one.
# Exit codes: 0 done, 1 error, 3 refused because of unsaved work (rerun with --force once the user agrees).

set -u
DEV_ROOT="${PANTHER_DEV_ROOT:-$HOME/development}"
MAX_PER_REPO=3
MARKER=".panther-worktree.json"
NAME_RE='^[a-z0-9]+(-[a-z0-9]+)*$'
DEP_FILES_RE='(^|/)(package\.json|package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|requirements[^/]*\.txt|pyproject\.toml|poetry\.lock|uv\.lock|Pipfile(\.lock)?|composer\.(json|lock)|Gemfile(\.lock)?|go\.(mod|sum))$'

die() { echo "panther: $*" >&2; exit 1; }
command -v git >/dev/null || die "git is required"
command -v jq >/dev/null || die "jq is required"

now() { date +%s; }

# Fingerprint of the dependency manifests and lock files tracked in a checkout.
deps_fp() {
  (cd "$1" && git ls-files | grep -E "$DEP_FILES_RE" | grep -v node_modules | sort | tr '\n' '\0' | xargs -0 shasum 2>/dev/null | shasum | cut -c1-16)
}

# Set KEY=VALUE in an env file, replacing an existing line.
set_env() {
  local file="$1" key="$2" value="$3" tmp
  tmp=$(mktemp)
  awk -v k="$key" -v v="$value" 'BEGIN{d=0} $0 ~ "^"k"=" {if(!d) print k"="v; d=1; next} {print} END{if(!d) print k"="v}' "$file" > "$tmp" && mv "$tmp" "$file"
}

# First value of KEY in an env file, quotes removed.
get_env() {
  [ -f "$1" ] || return 0
  grep -E "^$2=" "$1" | head -1 | cut -d= -f2- | sed -E 's/^["'"'"'](.*)["'"'"']$/\1/'
}

resolve_repo() {
  local a="$1" p=""
  if [ -d "$a" ]; then
    p=$(cd "$a" && git rev-parse --show-toplevel 2>/dev/null) || die "$a is not a git repository"
  else
    p=$(find "$DEV_ROOT" -maxdepth 3 \( -name node_modules -o -name '.panther.*' \) -prune -o -type d -name "$a" -print 2>/dev/null |
      while read -r d; do [ -e "$d/.git" ] && echo "$d"; done | head -1)
    [ -n "$p" ] || die "no repository named '$a' in $DEV_ROOT"
  fi
  case "$(basename "$p")" in .panther.*) die "$p is a Panther worktree; name its parent repository instead" ;; esac
  echo "$p"
}

# Path of a worktree from <repo> <name>, or from a path to the worktree itself.
resolve_wt() {
  if [ $# -eq 1 ] && [ -d "$1" ] && case "$(basename "$1")" in .panther.*) true ;; *) false ;; esac; then
    (cd "$1" && pwd)
    return
  fi
  [ $# -ge 2 ] || die "name the repository and the worktree: <repo> <name>"
  local repo; repo=$(resolve_repo "$1") || exit 1
  local wt; wt="$(dirname "$repo")/.panther.$(basename "$repo").$2"
  [ -d "$wt" ] || die "no worktree at $wt"
  echo "$wt"
}

m() { jq -r "$2 // empty" "$1/$MARKER" 2>/dev/null; }

# Unsaved work in a worktree, one reason per line; empty when it is safe to remove.
unsaved() {
  local wt="$1" base changes ahead
  [ -f "$wt/$MARKER" ] || { echo "no marker file (not made by Panther)"; return; }
  git -C "$wt" rev-parse --git-dir >/dev/null 2>&1 || { echo "git no longer knows this worktree"; return; }
  changes=$(git -C "$wt" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  [ "$changes" -gt 0 ] && echo "$changes uncommitted change(s)"
  base=$(m "$wt" .base_branch)
  if git -C "$wt" rev-parse -q --verify "$base" >/dev/null 2>&1; then
    ahead=$(git -C "$wt" rev-list --count HEAD --not "$base" --remotes 2>/dev/null)
  else
    ahead=$(git -C "$wt" rev-list --count HEAD --not "$(m "$wt" .base_commit)" --remotes 2>/dev/null)
  fi
  [ "${ahead:-0}" -gt 0 ] && echo "$ahead commit(s) not merged into $base and not pushed"
}

port_in_use() {
  local p="$1" f
  for f in $(find "$DEV_ROOT" -maxdepth 4 -name "$MARKER" -path '*/.panther.*' 2>/dev/null); do
    [ "$(jq -r '.port // empty' "$f")" = "$p" ] && return 0
  done
  return 1
}

cmd_new() {
  [ $# -ge 2 ] || die "usage: new <repo> <name> [goal...]"
  local repo; repo=$(resolve_repo "$1") || exit 1
  local name="$2"; shift 2
  local goal="${*:-}"
  [[ "$name" =~ $NAME_RE ]] || die "worktree name must be lowercase with hyphens only, like fix-login: '$name'"

  local rname parent wt branch count base_branch base_commit common
  rname=$(basename "$repo"); parent=$(dirname "$repo")
  wt="$parent/.panther.$rname.$name"; branch="panther/$name"
  [ -e "$wt" ] && die "$wt already exists"
  count=$(find "$parent" -maxdepth 1 -type d -name ".panther.$rname.*" | wc -l | tr -d ' ')
  [ "$count" -lt "$MAX_PER_REPO" ] || die "$rname already has $count worktrees (limit $MAX_PER_REPO). Finish one first: done $rname <name>"
  git -C "$repo" show-ref --verify --quiet "refs/heads/$branch" && die "branch $branch already exists in $rname"
  base_commit=$(git -C "$repo" rev-parse -q --verify HEAD) || die "$rname has no commits yet"
  base_branch=$(git -C "$repo" symbolic-ref --short -q HEAD || echo "$base_commit")

  # Entries git must ignore in every worktree: links to shared folders and Panther's own files.
  common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
  mkdir -p "$common/info"; touch "$common/info/exclude"
  for e in "$MARKER" node_modules .venv venv vendor .env; do
    grep -qxF "$e" "$common/info/exclude" || echo "$e" >> "$common/info/exclude"
  done

  git -C "$repo" worktree add -q -b "$branch" "$wt" "$base_commit" >/dev/null 2>&1 || die "git could not create the worktree"

  # Checked-out content that git does not create by itself.
  [ -f "$wt/.gitmodules" ] && git -C "$wt" submodule update --init --recursive -q
  if command -v git-lfs >/dev/null && grep -qs 'filter=lfs' "$wt/.gitattributes"; then git -C "$wt" lfs pull >/dev/null 2>&1; fi

  # Rule 1: share installed dependencies with the parent instead of reinstalling.
  local linked=() d rel
  while IFS= read -r d; do
    rel="${d#"$repo"/}"
    if [ -d "$wt/$(dirname "$rel")" ] && [ ! -e "$wt/$rel" ]; then ln -s "$d" "$wt/$rel" && linked+=("$rel"); fi
  done < <(find "$repo" -maxdepth 4 \( -name .git -o -name '.panther.*' \) -prune -o -type d \( -name node_modules -o -name .venv -o -name venv \) -prune -print 2>/dev/null)
  if [ -f "$repo/composer.json" ] && [ -d "$repo/vendor" ] && [ ! -e "$wt/vendor" ]; then ln -s "$repo/vendor" "$wt/vendor" && linked+=("vendor"); fi

  # Rule 2: the worktree's own .env, from .env.example, never from the parent's .env.
  local envf="$wt/.env" parent_env="$repo/.env"
  if [ -f "$wt/.env.example" ]; then cp "$wt/.env.example" "$envf"; else : > "$envf"; fi

  local base_port port off=1
  base_port=$(get_env "$parent_env" PORT); [ -n "$base_port" ] || base_port=$(get_env "$wt/.env.example" PORT)
  [[ "$base_port" =~ ^[0-9]+$ ]] || base_port=3000
  while port_in_use $((base_port + off)); do off=$((off + 1)); done
  port=$((base_port + off))
  set_env "$envf" PORT "$port"

  # A Python environment shared with the parent may hold an editable install of the parent's
  # code; putting the worktree first on PYTHONPATH makes imports use the worktree's code.
  local l
  for l in "${linked[@]+"${linked[@]}"}"; do
    case "$l" in .venv|venv) if [ -d "$wt/src" ]; then set_env "$envf" PYTHONPATH "$wt/src"; else set_env "$envf" PYTHONPATH "$wt"; fi ;; esac
  done

  # SQLite: copy local database files (an instant clone on APFS).
  local copied_files=() f
  while IFS= read -r f; do
    rel="${f#"$repo"/}"
    git -C "$repo" ls-files --error-unmatch "$rel" >/dev/null 2>&1 && continue
    mkdir -p "$wt/$(dirname "$rel")"
    cp -c "$f" "$wt/$rel" 2>/dev/null || cp "$f" "$wt/$rel"
    copied_files+=("$rel")
  done < <(find "$repo" -maxdepth 3 \( -name .git -o -name node_modules -o -name '.panther.*' -o -name .venv -o -name venv \) -prune -o -type f \( -name '*.db' -o -name '*.sqlite' -o -name '*.sqlite3' \) -print 2>/dev/null)

  local db_url db_type="none" db_name="" db_note=""
  db_url=$(get_env "$parent_env" DATABASE_URL)
  case "$db_url" in
    postgres://*|postgresql://*)
      local host db new_db maint new_url
      host=$(printf '%s' "$db_url" | sed -E 's#^[a-z+]+://([^@/]*@)?(\[[^]]*\]|[^:/?]+).*#\2#')
      db=$(printf '%s' "$db_url" | sed -E 's#^[^/]*//[^/]*/([^?]*).*#\1#')
      case "$host" in
        localhost|127.0.0.1|::1|\[::1\])
          new_db="${db}_panther_${name//-/_}"
          maint=$(printf '%s' "$db_url" | sed -E "s#^([^/]*//[^/]*/)[^?]*#\1postgres#")
          new_url=$(printf '%s' "$db_url" | sed -E "s#^([^/]*//[^/]*/)[^?]*#\1$new_db#")
          if command -v psql >/dev/null; then
            if psql "$maint" -qtAc "CREATE DATABASE \"$new_db\" TEMPLATE \"$db\"" >/dev/null 2>&1 ||
              { psql "$maint" -qtAc "CREATE DATABASE \"$new_db\"" >/dev/null 2>&1 && pg_dump "$db_url" 2>/dev/null | psql -q "$new_url" >/dev/null 2>&1; }; then
              set_env "$envf" DATABASE_URL "$new_url"; db_type="postgres-copy"; db_name="$new_db"
            else
              db_note="could not copy Postgres database $db; DATABASE_URL left as a placeholder"
            fi
          else
            db_note="psql is not installed; DATABASE_URL left as a placeholder"
          fi ;;
        *) db_note="the database is remote ($host) and is never used from a worktree; DATABASE_URL left as a placeholder" ;;
      esac ;;
    file:*|sqlite:*)
      set_env "$envf" DATABASE_URL "${db_url//$repo/$wt}"; db_type="sqlite-copy" ;;
  esac
  [ "${#copied_files[@]}" -gt 0 ] && [ "$db_type" = none ] && db_type="sqlite-copy"

  local copied_json linked_json
  linked_json=$(printf '%s\n' "${linked[@]+"${linked[@]}"}" | jq -R . | jq -sc 'map(select(length>0))')
  copied_json=$(printf '%s\n' "${copied_files[@]+"${copied_files[@]}"}" | jq -R . | jq -sc 'map(select(length>0))')
  jq -n --arg repo "$rname" --arg repo_path "$repo" --arg name "$name" --arg branch "$branch" \
    --arg base_branch "$base_branch" --arg base_commit "$base_commit" --arg goal "$goal" \
    --argjson created "$(now)" --argjson port "$port" --arg db_type "$db_type" --arg db_name "$db_name" \
    --arg db_url_maint "${maint:-}" --argjson linked "$linked_json" --argjson copied "$copied_json" \
    --arg deps "$(deps_fp "$wt")" \
    '{panther_worktree: 1, repo: $repo, repo_path: $repo_path, name: $name, branch: $branch,
      base_branch: $base_branch, base_commit: $base_commit, goal: $goal, created: $created, port: $port,
      shared: $linked, copied_files: $copied,
      database: {type: $db_type, name: $db_name, maintenance_url: $db_url_maint},
      deps_fingerprint: $deps}' > "$wt/$MARKER"

  echo "Created $wt"
  echo "  branch:   $branch (from $base_branch)"
  echo "  goal:     ${goal:-none given}"
  echo "  shared:   ${linked[*]:-nothing to share}"
  echo "  port:     $port"
  echo "  database: $db_type${db_name:+ ($db_name)}${copied_files[*]:+, files: ${copied_files[*]}}"
  [ -n "$db_note" ] && echo "  note:     $db_note"
  echo "  .env:     generated from .env.example; other services keep placeholders (use test modes only)"
  return 0
}

describe() {
  local wt="$1" created age goal state deps
  if [ ! -f "$wt/$MARKER" ]; then
    echo "$wt"
    echo "    ! not made by Panther (no marker file)"
    return
  fi
  created=$(m "$wt" .created); age=$(( ($(now) - ${created:-0}) / 86400 ))
  goal=$(m "$wt" .goal)
  echo "$wt"
  echo "    repo $(m "$wt" .repo) · branch $(m "$wt" .branch) · ${age}d old · port $(m "$wt" .port) · database $(m "$wt" .database.type)"
  [ -n "$goal" ] && echo "    goal: $goal"
  state=$(unsaved "$wt")
  if [ -n "$state" ]; then printf '%s\n' "$state" | sed 's/^/    ! /'; else echo "    safe to remove"; fi
  deps=$(deps_fp "$wt")
  [ "$deps" != "$(m "$wt" .deps_fingerprint)" ] && echo "    ! dependency files changed: shared dependencies may not match (ask the user before installing)"
  return 0
}

all_worktrees() {
  find "$DEV_ROOT" -maxdepth 4 \( -name node_modules -o -name .git \) -prune -o -type d -name '.panther.*' -prune -print 2>/dev/null | sort
}

cmd_list() {
  local found=0 wt
  while IFS= read -r wt; do found=1; describe "$wt"; done < <(all_worktrees)
  [ "$found" = 1 ] || echo "No Panther worktrees in $DEV_ROOT."
}

remove_wt() {
  local wt="$1" repo branch db maint l
  repo=$(m "$wt" .repo_path); branch=$(m "$wt" .branch)
  db=$(m "$wt" .database.name); maint=$(m "$wt" .database.maintenance_url)
  if [ -n "$db" ] && [ -n "$maint" ] && command -v psql >/dev/null; then
    psql "$maint" -qtAc "DROP DATABASE IF EXISTS \"$db\"" >/dev/null 2>&1 || echo "panther: could not drop database $db" >&2
  fi
  # Unlink shared folders first so nothing can reach the parent's copies.
  find "$wt" -maxdepth 5 -type l \( -name node_modules -o -name .venv -o -name venv -o -name vendor \) -exec rm {} \; 2>/dev/null
  if [ -n "$repo" ] && [ -d "$repo" ]; then
    git -C "$repo" worktree remove --force "$wt" 2>/dev/null || rm -rf "$wt"
    [ -n "$branch" ] && git -C "$repo" branch -D "$branch" >/dev/null 2>&1
    git -C "$repo" worktree prune
  else
    rm -rf "$wt"
  fi
  echo "Removed $wt${branch:+ and branch $branch}${db:+ and database $db}"
}

cmd_done() {
  local force=0 args=() a
  for a in "$@"; do if [ "$a" = --force ]; then force=1; else args+=("$a"); fi; done
  local wt; wt=$(resolve_wt "${args[@]+"${args[@]}"}") || exit 1
  local why; why=$(unsaved "$wt")
  if [ -n "$why" ] && [ "$force" = 0 ]; then
    echo "Not removed: $wt has unsaved work:" >&2
    printf '%s\n' "$why" | sed 's/^/  - /' >&2
    echo "Commit and merge or push it, or rerun with --force once the user agrees to lose it." >&2
    exit 3
  fi
  remove_wt "$wt"
}

cmd_clear() {
  local confirm=0 force=0 a wt why safe=() unsafe=()
  for a in "$@"; do case "$a" in --confirm) confirm=1 ;; --force) force=1 ;; esac; done
  while IFS= read -r wt; do
    why=$(unsaved "$wt")
    if [ -z "$why" ]; then safe+=("$wt"); else unsafe+=("$wt"); fi
  done < <(all_worktrees)
  if [ $(( ${#safe[@]} + ${#unsafe[@]} )) -eq 0 ]; then echo "No Panther worktrees in $DEV_ROOT."; return 0; fi
  if [ "$confirm" = 0 ]; then
    echo "Dry run. Panther worktrees in $DEV_ROOT:"
    for wt in "${safe[@]+"${safe[@]}"}"; do echo "  remove: $wt"; done
    for wt in "${unsafe[@]+"${unsafe[@]}"}"; do echo "  has unsaved work (needs --force): $wt"; unsaved "$wt" | sed 's/^/      - /'; done
    echo "Rerun with --confirm to remove the safe ones, or --confirm --force to remove all."
    return 0
  fi
  for wt in "${safe[@]+"${safe[@]}"}"; do remove_wt "$wt"; done
  if [ "$force" = 1 ]; then
    for wt in "${unsafe[@]+"${unsafe[@]}"}"; do remove_wt "$wt"; done
  else
    for wt in "${unsafe[@]+"${unsafe[@]}"}"; do echo "Kept (unsaved work): $wt"; done
  fi
}

cmd_stale() {
  local days="${1:-7}" wt created age out=""
  while IFS= read -r wt; do
    [ -f "$wt/$MARKER" ] || { out="$out
- $wt was not made by Panther: offer to remove it."; continue; }
    created=$(m "$wt" .created); age=$(( ($(now) - ${created:-0}) / 86400 ))
    [ "$age" -ge "$days" ] && out="$out
- $wt is ${age} days old (goal: $(m "$wt" .goal)): offer to finish it or remove it."
  done < <(all_worktrees)
  [ -n "$out" ] && printf 'Panther: stale worktrees on this computer.%s\n' "$out"
  return 0
}

case "${1:-}" in
  new) shift; cmd_new "$@" ;;
  list) cmd_list ;;
  done) shift; cmd_done "$@" ;;
  clear) shift; cmd_clear "$@" ;;
  stale) shift; cmd_stale "$@" ;;
  *) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
