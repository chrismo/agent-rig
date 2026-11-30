#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

REX_PANE_NAME="$BATS_TEST_DIRNAME/rex-pane-name"

setup() {
  TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rex-pane-name-test.XXXXXX")"
  CALLS="$TEST_DIR/calls"
  : > "$CALLS"
  mkdir -p "$TEST_DIR/bin" "$TEST_DIR/sessions"
  cat > "$TEST_DIR/bin/rex" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$CALLS"
case "\$1 \$2" in
  "window ls")
    [[ -n "\${REX_STUB_NO_SNAPSHOT:-}" ]] && exit 1
    printf '{"windows":['; paste -sd, "$TEST_DIR/tabs"; printf ']}\n' ;;
esac
EOF
  chmod +x "$TEST_DIR/bin/rex"
  export PATH="$TEST_DIR/bin:$PATH"
  export REX_BLOCK=block:b1
  export CLAUDE_SESSIONS_META_DIR="$TEST_DIR/sessions"
  export REX_PANE_NAME_FOREGROUND=1
  layout "w1|Window 2fb3a616|b1=shell"
}

teardown() {
  rm -rf "$TEST_DIR"
}

# layout "w1|tab label|b1=pane label,b2=pane label" ... — one argument per tab.
layout() {
  : > "$TEST_DIR/tabs"
  local spec w t panes blocks pane
  local -a p
  for spec in "$@"; do
    IFS='|' read -r w t panes <<<"$spec"
    blocks=""
    IFS=',' read -ra p <<<"$panes"
    for pane in "${p[@]}"; do
      blocks+="${blocks:+,}{\"block_id\":\"block:${pane%%=*}\",\"label\":\"${pane#*=}\"}"
    done
    printf '{"window_id":"window:%s","label":"%s","layers":[{"blocks":[%s]}]}\n' \
      "$w" "$t" "$blocks" >> "$TEST_DIR/tabs"
  done
}

pane_named() { grep '^block rename' "$CALLS" | sed 's/^block rename block:b1 //'; }
tab_named() { grep '^window rename' "$CALLS" | sed 's/^window rename -s block:b1 window:w1 //'; }

registry() { # sessionId cwd name nameSource kind
  printf '{"pid":1,"sessionId":"%s","cwd":"%s","name":"%s","nameSource":"%s","kind":"%s"}\n' \
    "$1" "$2" "$3" "$4" "$5" > "$TEST_DIR/sessions/1.json"
}

hook_input() { printf '{"session_id":"%s","cwd":"/somewhere/else"}' "$1"; }
end_input() { printf '{"session_id":"%s","reason":"%s"}' "$1" "$2"; }

@test "names the pane after the argument" {
  run "$REX_PANE_NAME" "refactor auth"
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "refactor auth" ]
}

@test "with no argument, names the pane after the last part of PWD" {
  mkdir -p "$TEST_DIR/work/agent-rig"
  cd "$TEST_DIR/work/agent-rig"
  run "$REX_PANE_NAME"
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "agent-rig" ]
}

@test "an empty argument falls back to PWD too" {
  mkdir -p "$TEST_DIR/work/plimsoll"
  cd "$TEST_DIR/work/plimsoll"
  run "$REX_PANE_NAME" ""
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "plimsoll" ]
}

@test "a tab still on Rex's default name takes the pane's name" {
  run "$REX_PANE_NAME" first
  [ "$status" -eq 0 ]
  [ "$(tab_named)" = "first" ]
}

@test "a tab that already has a name keeps it" {
  layout "w1|plimsoll|b1=shell"
  run "$REX_PANE_NAME" second
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "second" ]
  [ -z "$(tab_named)" ]
}

@test "a tab named after this pane follows the pane's rename" {
  layout "w1|agent-rig|b1=agent-rig"
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ "$(tab_named)" = "catch-up" ]
}

@test "a tab named after another pane keeps its name when this pane renames" {
  layout "w1|plimsoll|b1=agent-rig,b2=plimsoll"
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ -z "$(tab_named)" ]
}

@test "a tab whose label another pane in it still carries stays put" {
  layout "w1|agent-rig|b1=agent-rig,b2=agent-rig"
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ -z "$(tab_named)" ]
}

@test "a tab named after a pane that moved to another tab is claimed" {
  layout "w1|stream-bundles|b1=agent-rig,b2=shell" "w2|plimsoll|b3=stream-bundles"
  run "$REX_PANE_NAME" agent-rig
  [ "$status" -eq 0 ]
  [ -z "$(pane_named)" ]
  [ "$(tab_named)" = "agent-rig" ]
}

@test "a hand-named tab matching no pane anywhere keeps its name" {
  layout "w1|auth work|b1=agent-rig,b2=shell" "w2|plimsoll|b3=stream-bundles"
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ -z "$(tab_named)" ]
}

@test "nothing changed: one snapshot, no renames" {
  layout "w1|catch-up|b1=catch-up"
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "window ls -s block:b1 --json" ]
}

@test "outside Rex it does nothing" {
  unset REX_BLOCK
  run "$REX_PANE_NAME" anything
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "no snapshot from Rex: the pane is still named, the tab is not" {
  export REX_STUB_NO_SNAPSHOT=1
  run "$REX_PANE_NAME" anything
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "anything" ]
  [ -z "$(tab_named)" ]
}

@test "the block is missing from the snapshot: the pane is still named, the tab is not" {
  layout "w9|Window 2fb3a616|b9=shell"
  run "$REX_PANE_NAME" anything
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "anything" ]
  [ -z "$(tab_named)" ]
}

@test "--claude: a /rename name wins" {
  registry s1 /Users/x/modev/agent-rig stream-bundles user interactive
  run "$REX_PANE_NAME" --claude < <(hook_input s1)
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "stream-bundles" ]
}

@test "--claude: a derived name is ignored for the launch dir's last part" {
  registry s1 /Users/x/modev/agent-rig agent-rig-d6 derived interactive
  run "$REX_PANE_NAME" --claude < <(hook_input s1)
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "agent-rig" ]
}

@test "--claude: no registry record for the session, no rename" {
  registry other /Users/x/modev/agent-rig whatever user interactive
  run "$REX_PANE_NAME" --claude < <(hook_input s1)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "--claude: tolerates spacing in the hook JSON" {
  registry s1 /Users/x/modev/agent-rig named user interactive
  run "$REX_PANE_NAME" --claude <<<'{ "session_id" : "s1", "cwd": "/x" }'
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "named" ]
}

@test "--claude: a non-interactive session leaves the pane alone" {
  registry s1 /Users/x/modev/sub bg-thing user bg
  run "$REX_PANE_NAME" --claude < <(hook_input s1)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "--claude-end: on quit the pane falls back to the launch dir, and its tab follows" {
  mkdir -p "$TEST_DIR/work/agent-rig"
  cd "$TEST_DIR/work/agent-rig"
  layout "w1|catch-up|b1=catch-up"
  CLAUDE_CODE_ENTRYPOINT=cli run "$REX_PANE_NAME" --claude-end < <(end_input s1 prompt_input_exit)
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "agent-rig" ]
  [ "$(tab_named)" = "agent-rig" ]
}

@test "--claude-end: /clear leaves the labels alone" {
  CLAUDE_CODE_ENTRYPOINT=cli run "$REX_PANE_NAME" --claude-end < <(end_input s1 clear)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "--claude-end: /resume leaves the labels alone" {
  CLAUDE_CODE_ENTRYPOINT=cli run "$REX_PANE_NAME" --claude-end < <(end_input s1 resume)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "--claude-end: a claude -p ending leaves the pane alone" {
  CLAUDE_CODE_ENTRYPOINT=sdk-cli run "$REX_PANE_NAME" --claude-end < <(end_input s1 other)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "--claude-end: no entrypoint at all, no rename" {
  unset CLAUDE_CODE_ENTRYPOINT
  run "$REX_PANE_NAME" --claude-end < <(end_input s1 other)
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "without the foreground switch the rename still happens, detached" {
  unset REX_PANE_NAME_FOREGROUND
  run "$REX_PANE_NAME" later
  [ "$status" -eq 0 ]
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -n "$(tab_named)" ] && break; sleep 0.1; done
  [ "$(pane_named)" = "later" ]
  [ "$(tab_named)" = "later" ]
}
