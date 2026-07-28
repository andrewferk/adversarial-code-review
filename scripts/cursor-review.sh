#!/usr/bin/env bash
#
# cursor-review.sh — drive a Cursor-hosted reviewer through one adversarial
# review round. No model in this loop: every decision here is mechanical, so a
# daemon can wrap the identical CLI later.
#
# Subcommands
#   init      <branch>                          create reviewer worktree + chat, write state
#   sync      <branch>                          move the reviewer worktree to the branch head
#   rounddir  <branch> <round>                  print (creating) this round's artifact directory
#   challenge <branch> <prompt-file> <out-file> run the reviewer, write report + verdict
#   confirm   <branch> <prompt-file> <out-file> same, on the same resumed chat
#   status    <branch>                          print state as JSON
#   cleanup   <branch>                          remove worktree and state
#
# Exit codes are the control signal, so a caller branches without re-reading a
# long report:
#   0   APPROVE
#   10  BLOCK
#   20  verdict block missing or malformed
#   30  reviewer worktree dirty (isolation violated)
#   1   CLI, auth, config, or usage failure

set -euo pipefail

STATE_ROOT="${ADVERSARIAL_REVIEW_HOME:-$HOME/.adversarial-review}"

# --- exits ------------------------------------------------------------------

die() { printf 'cursor-review: %s\n' "$1" >&2; exit "${2:-1}"; }

usage() {
  cat >&2 <<'EOF'
usage: cursor-review.sh <subcommand>

  init      <branch>                          create reviewer worktree + chat, write state
  sync      <branch>                          move the reviewer worktree to the branch head
  rounddir  <branch> <round>                  print (creating) this round's artifact directory
  challenge <branch> <prompt-file> <out-file> run the reviewer, write report + verdict
  confirm   <branch> <prompt-file> <out-file> same, on the same resumed chat
  status    <branch>                          print state as JSON
  cleanup   <branch>                          remove worktree and state

exit codes: 0 APPROVE · 10 BLOCK · 20 malformed verdict · 30 reviewer worktree dirty · 1 failure
EOF
  exit 1
}

# --- repo identity ----------------------------------------------------------

# Resolved once, in the top-level shell. `die` inside a $(...) only kills the
# subshell, so anything that can fail is hoisted out of the string builders
# below and settled here, where exiting actually exits.
REPO_ROOT=""; REPO_SLUG=""; CONFIG_FILE=""

init_context() {
  local common
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) \
    || die "not inside a git repository"
  # The main checkout, even when invoked from a linked worktree:
  # --git-common-dir always points at the primary .git directory.
  REPO_ROOT=$(dirname "$common")
  REPO_SLUG=$(basename "$REPO_ROOT")
  CONFIG_FILE="$REPO_ROOT/docs/agents/adversarial-review.md"
}

branch_slug() { printf '%s' "${1//\//-}"; }

# Deliberately does not `die` — see the note above. It returns non-zero and the
# caller, running in the top-level shell, is the one that exits.
branch_head() { git rev-parse --verify "$1^{commit}" 2>/dev/null; }

state_file() { printf '%s/state/%s/%s.json' "$STATE_ROOT" "$REPO_SLUG" "$(branch_slug "$1")"; }

worktree_path() { printf '%s/worktrees/%s/%s' "$STATE_ROOT" "$REPO_SLUG" "$(branch_slug "$1")"; }

# --- config -----------------------------------------------------------------

# Config lives at <repo>/docs/agents/adversarial-review.md, beside the
# issue-tracker.md the mattpocock skills already expect. Only the fenced yaml
# block is parsed; the surrounding prose is for humans.
require_config() {
  [ -f "$CONFIG_FILE" ] || die "no config at $CONFIG_FILE — run /setup-adversarial-review"
}

config_get() {
  local key="$1" file="$CONFIG_FILE"
  [ -f "$file" ] || return 0
  awk -v key="$key" '
    /^```yaml[[:space:]]*$/ { inblock = 1; next }
    /^```/                  { inblock = 0 }
    inblock {
      idx = index($0, ":")
      if (idx == 0) next
      k = substr($0, 1, idx - 1)
      v = substr($0, idx + 1)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
      if (k == key) { print v; exit }
    }
  ' "$file"
}

# --- state ------------------------------------------------------------------

require_state() {
  [ -f "$(state_file "$1")" ] || die "no review session for branch '$1' — run 'init' first"
}

state_get() {
  local file
  file=$(state_file "$1")
  [ -f "$file" ] || return 0
  jq -r --arg k "$2" '.[$k] // empty' "$file"
}

state_put() {
  local file tmp
  file=$(state_file "$1"); shift
  mkdir -p "$(dirname "$file")"
  [ -f "$file" ] || printf '{}' > "$file"
  tmp="$file.tmp"
  jq "$@" "$file" > "$tmp" && mv "$tmp" "$file"
}

# --- subcommands ------------------------------------------------------------

cmd_init() {
  local branch="$1" wt sha chat
  wt=$(worktree_path "$branch")
  sha=$(branch_head "$branch") || die "branch '$branch' does not resolve"

  if [ -d "$wt" ]; then
    git -C "$wt" checkout --detach --quiet "$sha" || die "could not reuse reviewer worktree at $wt"
  else
    mkdir -p "$(dirname "$wt")"
    git worktree add --detach --quiet "$wt" "$sha" || die "could not create reviewer worktree at $wt"
  fi

  # Reuse the chat if this branch already has one, so re-running init mid-loop
  # doesn't throw away the reviewer's memory of earlier rounds.
  chat=$(jq -r '.chat_id // empty' "$(state_file "$branch")" 2>/dev/null || true)
  if [ -z "$chat" ]; then
    chat=$(cursor-agent create-chat) || die "cursor-agent create-chat failed — check 'cursor-agent status'"
    chat=$(printf '%s' "$chat" | tr -d '[:space:]')
    [ -n "$chat" ] || die "cursor-agent create-chat returned no chat id"
  fi

  state_put "$branch" \
    --arg repo "$REPO_SLUG" --arg branch "$branch" --arg wt "$wt" \
    --arg chat "$chat" --arg head "$sha" \
    '.repo=$repo | .branch=$branch | .worktree=$wt | .chat_id=$chat | .head=$head | .previous_head=$head'

  printf 'chat_id=%s\nworktree=%s\nhead=%s\n' "$chat" "$wt" "$sha"
}

# Move the reviewer's frozen copy forward to the branch head, remembering where
# it was. The old head becomes the confirm round's fixed point, so the
# regression scan covers only the commits the fixes introduced.
cmd_sync() {
  local branch="$1" wt prev sha
  require_state "$branch"
  wt=$(state_get "$branch" worktree)
  prev=$(state_get "$branch" head)
  sha=$(branch_head "$branch") || die "branch '$branch' does not resolve"

  git -C "$wt" checkout --detach --quiet "$sha" || die "could not move reviewer worktree to $sha"
  state_put "$branch" --arg prev "$prev" --arg head "$sha" '.previous_head=$prev | .head=$head'

  printf 'previous_head=%s\nhead=%s\n' "$prev" "$sha"
}

# Both rounds are the same mechanical act; only the prompt differs.
run_round() {
  local branch="$1" prompt="$2" out="$3"
  local wt chat model raw line result dirty verdict decision

  [ -f "$prompt" ] || die "prompt file not found: $prompt"
  require_config
  require_state "$branch"
  wt=$(state_get "$branch" worktree)
  chat=$(state_get "$branch" chat_id)
  model=$(config_get reviewer_model)
  [ -n "$model" ] || die "reviewer_model is unset in $CONFIG_FILE — it is required and has no default"
  [ -n "$chat" ] || die "no chat id in state for branch '$branch' — run 'init'"
  [ -d "$wt" ] || die "reviewer worktree missing at $wt — run 'init'"

  mkdir -p "$(dirname "$out")"
  raw="$out.raw.json"

  if ! cursor-agent -p --resume "$chat" --model "$model" --force \
        --workspace "$wt" --output-format json \
        < "$prompt" > "$raw" 2> "$out.stderr"; then
    die "cursor-agent failed (see $out.stderr)" 1
  fi

  # --output-format json emits one result object; tolerate leading noise by
  # taking the last non-blank line.
  line=$(awk 'NF' "$raw" | tail -n 1)
  jq -e 'type == "object"' <<<"$line" >/dev/null 2>&1 \
    || die "cursor-agent returned unparseable output (see $raw)" 1
  if [ "$(jq -r '.is_error // false' <<<"$line")" = "true" ]; then
    die "cursor-agent reported an error: $(jq -r '.result // "unknown"' <<<"$line")" 1
  fi

  result=$(jq -r '.result // empty' <<<"$line")
  [ -n "$result" ] || die "cursor-agent returned an empty result (see $raw)" 1
  printf '%s\n' "$result" > "$out"

  # Isolation is physical, and this is where we prove it held.
  dirty=$(git -C "$wt" status --porcelain)
  if [ -n "$dirty" ]; then
    printf '%s\n' "$dirty" > "$out.dirty.txt"
    printf 'cursor-review: reviewer worktree is dirty (%s) — see %s\n' "$wt" "$out.dirty.txt" >&2
    exit 30
  fi

  verdict=$(extract_verdict "$out")
  if [ -z "$verdict" ] || ! jq -e '.verdict and (.standards | type == "array") and (.spec | type == "array")' <<<"$verdict" >/dev/null 2>&1; then
    printf 'cursor-review: no well-formed verdict block in %s\n' "$out" >&2
    exit 20
  fi
  printf '%s\n' "$verdict" | jq '.' > "$out.verdict.json"

  decision=$(jq -r '.verdict' <<<"$verdict")
  case "$decision" in
    APPROVE) exit 0 ;;
    BLOCK)   exit 10 ;;
    *)
      printf 'cursor-review: verdict is "%s"; expected APPROVE or BLOCK\n' "$decision" >&2
      exit 20
      ;;
  esac
}

# The wire contract says one fenced json block appended below the report. Take
# the last one, so a json example quoted inside the prose can't win.
extract_verdict() {
  awk '
    /^[[:space:]]*```json[[:space:]]*$/ { inblock = 1; buf = ""; next }
    inblock && /^[[:space:]]*```[[:space:]]*$/ { inblock = 0; last = buf; next }
    inblock { buf = buf $0 "\n" }
    END { printf "%s", last }
  ' "$1"
}

# Round artifacts live outside the reviewer worktree on purpose: anything
# written inside it would register as an isolation violation.
cmd_rounddir() {
  local dir
  dir=$(printf '%s/rounds/%s/%s/round-%s' "$STATE_ROOT" "$REPO_SLUG" "$(branch_slug "$1")" "$2")
  mkdir -p "$dir"
  printf '%s\n' "$dir"
}

cmd_status() {
  require_state "$1"
  jq '.' "$(state_file "$1")"
}

cmd_cleanup() {
  local branch="$1" wt file
  file=$(state_file "$branch")
  wt=$(jq -r '.worktree // empty' "$file" 2>/dev/null || true)
  [ -n "$wt" ] || wt=$(worktree_path "$branch")

  if [ -d "$wt" ]; then
    git worktree remove --force "$wt" 2>/dev/null || rm -rf "$wt"
  fi
  git worktree prune
  rm -f "$file"
  printf 'cleaned %s\n' "$wt"
}

# --- dispatch ---------------------------------------------------------------

command -v jq >/dev/null 2>&1 || die "jq is required"
command -v cursor-agent >/dev/null 2>&1 || die "cursor-agent is required"

[ $# -ge 1 ] || usage
sub="$1"; shift
init_context

case "$sub" in
  init)      [ $# -eq 1 ] || usage; cmd_init "$1" ;;
  sync)      [ $# -eq 1 ] || usage; cmd_sync "$1" ;;
  rounddir)  [ $# -eq 2 ] || usage; cmd_rounddir "$1" "$2" ;;
  challenge) [ $# -eq 3 ] || usage; run_round "$1" "$2" "$3" ;;
  confirm)   [ $# -eq 3 ] || usage; run_round "$1" "$2" "$3" ;;
  status)    [ $# -eq 1 ] || usage; cmd_status "$1" ;;
  cleanup)   [ $# -eq 1 ] || usage; cmd_cleanup "$1" ;;
  *)         usage ;;
esac
