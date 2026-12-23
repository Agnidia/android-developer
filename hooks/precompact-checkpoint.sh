#!/usr/bin/env bash
# PreCompact → state checkpoint (android-developer plugin, v1.11.0+).
# Copies .context/state.json to .context/state.checkpoint-<ts>.json before
# auto-compaction so long android-developer sessions survive context summarization.
# Pairs with the PostCompact recovery prose in
# CORPFLOW.md.
#
# When an orchestrator is present it owns state.json and runs its own
# precompact hook; this checkpoint is harmless and idempotent (timestamped
# copy). Exit code is always 0 — never blocks compaction.
set -eu

SELF_TEST=0
[ "${1:-}" = "--self-test" ] && SELF_TEST=1

# agent_fields <payload> — {agent_id, agent_type} when a subagent compacts. The main
# conversation sends neither, and an unreadable payload yields {}: attribution is
# optional and must never stop the checkpoint.
agent_fields() {
  printf '%s' "$1" | jq -c '
    {agent_id, agent_type} | with_entries(select(.value | type == "string" and . != ""))
  ' 2>/dev/null || printf '{}'
}

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-.}"
CONTEXT_DIR="$PROJECT_DIR/.context"
LOG_DIR="$CONTEXT_DIR/logs"
STATE_FILE="$CONTEXT_DIR/state.json"

mkdir -p "$LOG_DIR"

TS=$(date -u +%Y%m%d-%H%M%S)
CHECKPOINT="$CONTEXT_DIR/state.checkpoint-$TS.json"

if [ "$SELF_TEST" -eq 1 ]; then
  TMP=$(mktemp -d)
  printf '%s\n' '{"run_index":3,"stages":{}}' > "$TMP/state.json"
  touch "$TMP/planning-0.md"
  CKPT="$TMP/state.checkpoint-test.json"
  cp -p "$TMP/state.json" "$CKPT"
  [ -f "$CKPT" ] || { echo "precompact-checkpoint: self-test FAIL (checkpoint missing)"; rm -rf "$TMP"; exit 1; }
  if command -v jq >/dev/null 2>&1; then
    ARTS=$(find "$TMP" -maxdepth 1 -type f -name 'planning-*.md' 2>/dev/null | sort | jq -R . | jq -s . || echo '[]')
    IDX=$(jq -r '.run_index // "unknown"' "$CKPT" 2>/dev/null || echo "unknown")
    [ "$IDX" = "3" ] && printf '%s' "$ARTS" | jq -e 'length > 0' >/dev/null 2>&1 \
      || { echo "precompact-checkpoint: self-test FAIL (jq validation)"; rm -rf "$TMP"; exit 1; }
  fi
  rm -rf "$TMP"
  if command -v jq >/dev/null 2>&1; then
    [ "$(agent_fields '{"agent_id":"a1","agent_type":"android-developer:x","trigger":"auto"}')" \
      = '{"agent_id":"a1","agent_type":"android-developer:x"}' ] \
      && [ "$(agent_fields '{"trigger":"auto"}')" = '{}' ] \
      && [ "$(agent_fields 'not json')" = '{}' ] \
      || { echo "precompact-checkpoint: self-test FAIL (agent fields)"; exit 1; }
  fi
  echo "precompact-checkpoint: self-test OK"
  exit 0
fi

AGENT='{}'
if [ ! -t 0 ] && command -v jq >/dev/null 2>&1; then
  AGENT=$(agent_fields "$(cat)")
  [ -n "$AGENT" ] || AGENT='{}'
fi

if [ ! -f "$STATE_FILE" ]; then
  if command -v jq >/dev/null 2>&1; then
    jq -cn --arg ts "$(date -u +%FT%TZ)" --argjson agent "$AGENT" '{
      ts: $ts,
      actor: "android-developer:hook:precompact",
      action: "precompact_checkpoint",
      result: "skipped",
      metadata: ({ advisory: true, reason: "no state.json" } + $agent)
    }' >> "$LOG_DIR/audit.jsonl" || true
  fi
  exit 0
fi

cp -p "$STATE_FILE" "$CHECKPOINT"

ARTIFACTS=$(find "$CONTEXT_DIR" -maxdepth 1 -type f \( \
  -name 'planning-*.md' -o -name 'coordination-*.md' -o -name 'development-*.md' \
\) 2>/dev/null | sort | jq -R . | jq -s . || echo '[]')

RUN_INDEX="unknown"
if command -v jq >/dev/null 2>&1; then
  RUN_INDEX=$(jq -r '.run_index // "unknown"' "$STATE_FILE" 2>/dev/null || echo "unknown")
fi

if command -v jq >/dev/null 2>&1; then
  jq -cn \
    --arg ts "$(date -u +%FT%TZ)" \
    --arg state_file "${CHECKPOINT#"$PROJECT_DIR"/}" \
    --arg run_index "$RUN_INDEX" \
    --argjson artifacts "$ARTIFACTS" \
    --argjson agent "$AGENT" '{
      ts: $ts,
      actor: "android-developer:hook:precompact",
      action: "precompact_checkpoint",
      result: "ok",
      metadata: ({
        advisory: true,
        state_file: $state_file,
        run_index: $run_index,
        artifacts: $artifacts
      } + $agent)
    }' >> "$LOG_DIR/audit.jsonl" || true
fi

exit 0
