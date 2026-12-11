#!/bin/bash
# Panther commit guard: blocks commits and pull requests that attribute Claude,
# and `git commit` when the staged changes hold
# .env files, private keys, or text that looks like an API key or token.
# Exit 2 blocks the command and shows the reason to Claude; exit 0 allows it.

input=$(cat)
command=$(printf '%s' "$input" | /usr/bin/jq -r '.tool_input.command // empty' 2>/dev/null)
cwd=$(printf '%s' "$input" | /usr/bin/jq -r '.cwd // empty' 2>/dev/null)

is_commit=0
printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+commit' && is_commit=1

# Fundamental rule: Claude is never attributed in commits or pull requests.
if [ "$is_commit" = 1 ] || printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])gh[[:space:]]+pr[[:space:]]+(create|edit|merge)'; then
  if printf '%s' "$command" | grep -Eiq 'co-authored-by:[^"'"'"']*(claude|anthropic)|generated with \[?claude|noreply@anthropic\.com|claude\.(ai|com)/(code|claude-code)'; then
    cat >&2 <<MSG
Panther blocked this command: it attributes Claude.
Fundamental rule: no Co-Authored-By: Claude trailer, no "Generated with Claude Code" line, and no Claude, Anthropic or AI attribution in commit messages or pull requests. Remove the attribution and run it again.
MSG
    exit 2
  fi
fi

# The secrets checks below only apply to commits.
[ "$is_commit" = 1 ] || exit 0

# A `git -C <dir> commit` runs in that directory.
dir=$(printf '%s' "$command" | sed -nE 's/.*git[[:space:]]+-C[[:space:]]+("([^"]+)"|([^[:space:]]+)).*/\2\3/p')
[ -n "$dir" ] && cwd="$dir"
[ -n "$cwd" ] && cd "$cwd" 2>/dev/null

# Nothing to check without git or outside a repository.
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

# `git commit -a` also commits unstaged changes to tracked files.
if printf '%s' "$command" | grep -Eq 'commit[^;&|]*[[:space:]](-a|--all|-[a-zA-Z]*a[a-zA-Z]*)([[:space:]]|$)'; then
  files=$( (git diff --cached --name-only; git diff --name-only) | sort -u)
  diff=$( git diff --cached -U0; git diff -U0 )
else
  files=$(git diff --cached --name-only)
  diff=$(git diff --cached -U0)
fi

# `git add ... && git commit` stages files after this check runs, so also look
# at what an add could pick up: changed tracked files and new, unignored files.
if printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+add'; then
  untracked=$(git ls-files --others --exclude-standard)
  files=$(printf '%s\n%s\n%s\n' "$files" "$(git diff --name-only)" "$untracked" | grep -v '^$' | sort -u)
  diff=$(printf '%s\n%s\n' "$diff" "$(git diff -U0)")
  while IFS= read -r f; do
    [ -f "$f" ] && [ "$(wc -c < "$f")" -lt 1000000 ] && diff=$(printf '%s\n%s\n' "$diff" "$(sed 's/^/+/' "$f")")
  done <<< "$untracked"
fi

problems=""

bad_files=$(printf '%s\n' "$files" | grep -Ei '(^|/)(\.env(\..*)?|id_(rsa|ed25519|ecdsa|dsa)|.*\.(pem|key|p12|pfx|keystore|jks)|credentials\.json|service-account.*\.json|\.npmrc|\.pypirc|\.netrc)$' | grep -Ev '\.env\.(example|sample|template)$')
[ -n "$bad_files" ] && problems="${problems}Files that must not be committed:
$(printf '%s\n' "$bad_files" | sed 's/^/  - /')
"

added=$(printf '%s\n' "$diff" | grep -E '^\+' | grep -Ev '^\+\+\+')
patterns='-----BEGIN ([A-Z]+ )?PRIVATE KEY-----|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,}|sk-(ant-|proj-)?[A-Za-z0-9_-]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|sk_live_[0-9a-zA-Z]{20,}|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.'
hits=$(printf '%s\n' "$added" | grep -Ec -- "$patterns")
[ "$hits" -gt 0 ] && problems="${problems}${hits} added line(s) look like a private key, API key or token.
"

[ -z "$problems" ] && exit 0

cat >&2 <<MSG
Panther secrets guard blocked this commit.
$problems
Unstage these (git restore --staged <file>), keep the secrets in .env or the macOS Keychain, and tell the user. Do not bypass this check.
MSG
exit 2
