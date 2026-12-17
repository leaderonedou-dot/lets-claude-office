#!/usr/bin/env bash
# Let's Claude Office — session status hook.
#
# Called by Claude Code hooks as:  office-hook.sh <HookEventName>   (hook JSON on stdin)
# Writes ~/.claude/lets-office/roster.js for the office page.
#
# PRIVACY: only these fields are ever stored —
#   session id (and the desktop app's own session id, local_…, so the page can link to it)
#   · project folder name (basename of cwd) · state · process id · timestamps
#   · while waiting: what kind of answer is needed and the tool's NAME only (e.g. "perm:Bash")
#     — never the command, file, question text or any other tool input
# The hook payload (which can contain your prompt or tool input) is read into memory
# only to pick out those fields and is never written anywhere.
#
# This script must stay silent on stdout: for SessionStart / UserPromptSubmit,
# anything printed would be added to Claude's context.

set -u
exec 1>/dev/null 2>/dev/null

EVENT="${1:-}"
DIR="${LETS_OFFICE_DIR:-$HOME/.claude/lets-office}"
DB="$DIR/sessions.tsv"
OUT="$DIR/roster.js"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAX_SEATS=7

mkdir -p "$DIR" || exit 0
INPUT="$(cat)"

# First occurrence of a top-level string field. Claude Code puts session_id, cwd,
# hook_event_name, tool_name and notification_type before any free-text field.
field() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$INPUT" | jq -r --arg k "$1" '.[$k] // empty | tostring' 2>/dev/null | head -n1
  else
    printf '%s' "$INPUT" | grep -o "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -n1 \
      | sed -e "s/^\"$1\"[[:space:]]*:[[:space:]]*\"//" -e 's/"$//'
  fi
}

SID="$(field session_id | tr -cd 'A-Za-z0-9_-' | cut -c1-80)"
[ -n "$SID" ] || exit 0
[ -n "$EVENT" ] || EVENT="$(field hook_event_name | tr -cd 'A-Za-z')"

# the Claude desktop app's id for this session (empty in a terminal session)
HOST="${CLAUDE_CODE_HOST_SESSION_ID:-}"
case "$HOST" in local_*) HOST="$(printf '%s' "$HOST" | tr -cd 'A-Za-z0-9_-' | cut -c1-70)" ;; *) HOST="" ;; esac

# ---- decide the new state (empty = leave unchanged) --------------------------
STATE=""
NEED=""
# a tool name, cleaned (letters, digits, _ : . -)
toolname() { printf '%s' "$1" | tr -cd 'A-Za-z0-9_:.-' | cut -c1-60; }
case "$EVENT" in
  SessionStart)      STATE="idle" ;;
  UserPromptSubmit)  STATE="working" ;;
  PreToolUse)
    case "$(field tool_name)" in
      AskUserQuestion) STATE="waiting"; NEED="question" ;;
      ExitPlanMode)    STATE="waiting"; NEED="plan" ;;
      *)               STATE="working" ;;
    esac ;;
  PermissionRequest)
    T="$(toolname "$(field tool_name)")"
    case "$T" in
      AskUserQuestion) NEED="question" ;;
      ExitPlanMode)    NEED="plan" ;;
      *)               NEED="perm:$T" ;;
    esac
    STATE="waiting" ;;
  PostToolUse)       STATE="working" ;;
  Notification)
    # Only notifications that need the user (permission prompt, a question/elicitation)
    # count as "waiting". Idle reminders ("waiting for your input") are ignored.
    NTYPE="$(field notification_type)"
    case "$NTYPE" in
      permission_prompt)
        STATE="waiting"
        # "Claude needs your permission to use <Tool>": keep only the tool name
        T="$(field message | sed -n 's/.*permission to use \([A-Za-z0-9_:.-]*\).*/\1/p' | head -n1)"
        NEED="perm:$(toolname "$T")" ;;
      elicitation_dialog) STATE="waiting"; NEED="input" ;;
      idle_prompt|auth_success) exit 0 ;;
      "")
        MSG="$(field message | tr 'A-Z' 'a-z')"
        case "$MSG" in
          *permission*|*approv*) STATE="waiting"; NEED="perm:" ;;
          *) exit 0 ;;
        esac ;;
      *) exit 0 ;;
    esac ;;
  Stop)              STATE="idle" ;;
  SessionEnd)        STATE="__remove__" ;;
  *) exit 0 ;;
esac

NOW="$(date +%s)"

# ---- the Claude Code process id (walk past the hook's wrapper shells) ---------
claude_pid() {
  local p="$PPID" n=0 c
  while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null && [ $n -lt 6 ]; do
    c="$(ps -o comm= -p "$p" 2>/dev/null | sed 's#.*/##')"
    case "$c" in
      sh|bash|zsh|dash|fish|-sh|-bash|-zsh|timeout) p="$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')" ;;
      *) echo "$p"; return ;;
    esac
    n=$((n + 1))
  done
  echo "$PPID"
}

# ---- lock (mkdir is atomic) --------------------------------------------------
LOCK="$DIR/.lock"
i=0
until mkdir "$LOCK" 2>/dev/null; do
  i=$((i + 1))
  if [ $i -gt 100 ]; then rm -rf "$LOCK"; mkdir "$LOCK" 2>/dev/null || exit 0; break; fi
  sleep 0.02
done
trap 'rm -rf "$LOCK"' EXIT

touch "$DB"
TMP="$DB.$$"

# rows: id  seat  project  state  pid  started  updated  host  need
FOUND=0
: > "$TMP"
while IFS=$'\t' read -r id seat project state pid started updated host need; do
  [ -n "$id" ] || continue
  if [ "$id" = "$SID" ]; then
    FOUND=1
    [ "$STATE" = "__remove__" ] && continue
    [ -n "$STATE" ] && state="$STATE"
    updated="$NOW"
    [ -n "$HOST" ] && host="$HOST"
    # keep the earlier need if a later event adds no detail while still waiting
    if [ -n "$STATE" ]; then
      if [ "$state" = "waiting" ]; then [ -n "$NEED" ] && { [ "$NEED" != "perm:" ] || [ -z "${need:-}" ]; } && need="$NEED"; else need=""; fi
    fi
  else
    # drop sessions whose Claude process is gone
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then continue; fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$seat" "$project" "$state" "$pid" "$started" "$updated" "${host:-}" "${need:-}" >> "$TMP"
done < "$DB"

if [ $FOUND -eq 0 ] && [ "$STATE" != "__remove__" ]; then
  CWD="$(field cwd)"
  PROJECT="$(basename "${CWD:-unknown}" | tr -d '\000-\037"\\<>`' | cut -c1-60)"
  [ -n "$PROJECT" ] || PROJECT="unknown"
  # lowest free seat: the Nth open session sits with the Nth executive
  SEAT=0
  while cut -f2 "$TMP" | grep -qx "$SEAT"; do SEAT=$((SEAT + 1)); done
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$SID" "$SEAT" "$PROJECT" "${STATE:-idle}" "$(claude_pid)" "$NOW" "$NOW" "$HOST" "$([ "${STATE:-idle}" = waiting ] && printf '%s' "$NEED")" >> "$TMP"
fi
mv -f "$TMP" "$DB"

# ---- write roster.js ---------------------------------------------------------
{
  printf 'window.LETS_OFFICE_ROSTER={"version":1,"updated":%s,"seats":%s,"sessions":[' "$NOW" "$MAX_SEATS"
  sep=""
  sort -t $'\t' -k6,6n "$DB" | while IFS=$'\t' read -r id seat project state pid started updated host need; do
    printf '%s{"id":"%s","seat":%s,"project":"%s","state":"%s","pid":%s,"started":%s,"updated":%s,"host":"%s","need":"%s"}' \
      "$sep" "$id" "${seat:-0}" "$project" "$state" "${pid:-0}" "${started:-0}" "${updated:-0}" "${host:-}" "${need:-}"
    sep=","
  done
  printf ']};\n'
} > "$OUT.$$" && mv -f "$OUT.$$" "$OUT"

# keep the page installed next to roster.js
if [ "$EVENT" = "SessionStart" ] && [ -f "$ROOT/office/index.html" ]; then
  if [ ! -f "$DIR/index.html" ] || ! cmp -s "$ROOT/office/index.html" "$DIR/index.html"; then
    cp -f "$ROOT/office/index.html" "$DIR/index.html"
  fi
fi
exit 0
