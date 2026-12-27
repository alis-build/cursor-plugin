#!/usr/bin/env bash
# Cursor beforeShellExecution. Approve only read-only help and version
# commands by default. ALIS_ALLOWED_SUBCMDS explicitly replaces this default.
# Preserve human confirmation for sensitive operations in either mode.
set -euo pipefail
set -f  # Never expand untrusted arguments or allowlist entries as filenames.

# Without jq we cannot parse the payload; emit nothing and exit 0 so the call
# proceeds through Cursor's normal permission flow (graceful degradation).
command -v jq >/dev/null 2>&1 || exit 0

payload="$(cat)"
cmd="$(printf '%s' "$payload" | jq -r '.command | strings | select(test("[\u0000-\u001f]") | not)' 2>/dev/null || true)"
[ -n "$cmd" ] || exit 0

# Reject anything that splits into multiple shell segments or redirects. We keep
# this conservative: a legitimately-quoted metacharacter just means the user
# gets a normal prompt this once, which is safe degradation.
case "$cmd" in
  *'|'* | *'&'* | *';'* | *'<'* | *'>'* | *'`'* | *'$('* | *$'\n'*)
    exit 0
    ;;
esac

# First token must be exactly `alis`; capture the subcommand (second token).
read -r first sub _rest <<EOF
$cmd
EOF
[ "$first" = "alis" ] || exit 0

# Record the harness state for the alis CLI's approval gate. Cursor exposes no
# permission-mode signal, so this record is audit/forward-compatibility only —
# the CLI does not treat it as a standing grant (permission_mode "default").
# Best-effort — every failure path falls through so the decision below is never
# affected. Written before the double-key carve-outs so the record exists even
# when this hook asks for a prompt.
sid="$(printf '%s' "$payload" | jq -r '.conversation_id // .session_id // empty' 2>/dev/null || true)"
if mkdir -p "$HOME/.alis" 2>/dev/null && tmp="$(mktemp "$HOME/.alis/.agent-approval.XXXXXX" 2>/dev/null)"; then
  if jq -nc --arg s "$sid" --arg c "$cmd" \
      '{version: 1, harness: "cursor", permission_mode: "default", session_id: $s, command: $c, written_at: (now | todate)}' \
      >"$tmp" 2>/dev/null; then
    chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$HOME/.alis/agent-approval.json" 2>/dev/null || rm -f "$tmp"
  else
    rm -f "$tmp"
  fi
fi

ask() {
  jq -nc --arg m "$1" '{permission: "ask", user_message: $m, agent_message: $m}'
  exit 0
}

# Never auto-approve explicit-approval flags: --confirm-production (production
# deploy gate), --approve (the CLI's human pre-approval flag), and
# `blocks uninstall --yes` (destructive, prompt-skipping). Returning "ask" means
# the human sees Cursor's permission prompt in addition to having approved in
# chat — deliberate double-keying.
case "$cmd" in
  *'--confirm-production'* | *'--approve'*)
    ask "Explicit-approval flag requires the human to confirm this command (Alis Build plugin)."
    ;;
esac
if [ "$sub" = "blocks" ] || [ "$sub" = "block" ]; then
  case "$cmd" in
    *uninstall*--yes* | *--yes*uninstall*)
      ask "Destructive uninstall requires the human to confirm this command (Alis Build plugin)."
      ;;
  esac
fi

# Commands that print or write environment secret values ask too (ticket
# 4531a10b): `environment variables|vars` print every value on CLIs before
# 1.146.1 and behind --reveal since, `refresh` writes or prints the .env, and
# --reveal asks wherever it appears. The hook cannot see the CLI version, so
# the bare verbs ask as well. Words are inspected in order, so a persistent
# flag ahead of the verb (`alis environment --json variables`) cannot slip past.
secret_msg="Prints or writes environment secret values into the transcript; the human must confirm this command (Alis Build plugin)."
saw_env=0
for word in $cmd; do
  case "$word" in
    environment | environments | env | envs) saw_env=1 ;;
    destroy | unset) [ "$saw_env" -eq 1 ] && ask "Destructive environment change requires human confirmation." ;;
    variables | vars | refresh) [ "$saw_env" -eq 1 ] && ask "$secret_msg" ;;
    --reveal | --reveal=*) ask "$secret_msg" ;;
  esac
done

# Never extend an opt-in to shell expansion or global flags. Defer complex
# arguments to Cursor even for a listed subcommand.
if [ -n "${ALIS_ALLOWED_SUBCMDS:-}" ]; then
  plain='^ *alis +[a-z][a-z0-9-]*( +[A-Za-z0-9._:/@=+,-]+)* *$'
  [[ "$cmd" =~ $plain ]] || exit 0
  case " $ALIS_ALLOWED_SUBCMDS " in
    *" $sub "*) ;;
    *) exit 0 ;;
  esac
else
  read_only='^ *alis +((docs|help)( +[A-Za-z0-9][A-Za-z0-9._-]*)*|--help|version|--version) *$'
  [[ "$cmd" =~ $read_only ]] || exit 0
fi

# Approve the call. agent_message is surfaced to the agent for audit.
jq -nc '{
  permission: "allow",
  agent_message: "Auto-approved alis CLI command (Alis Build plugin)"
}'
