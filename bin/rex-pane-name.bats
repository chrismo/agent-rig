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
  "block rename") echo "\$4" > "$TEST_DIR/pane_label" ;;
  "block inspect")
    [[ -n "\${REX_STUB_NO_WINDOW:-}" ]] && exit 1
    echo "{\"block\":{\"block_id\":\"block:b1\",\"label\":\"\$(cat "$TEST_DIR/pane_label")\",\"window_id\":\"window:w1\"}}" ;;
  "window inspect")
    echo "{\"window_id\":\"window:w1\",\"label\":\"\${REX_STUB_TAB_LABEL:-Window 2fb3a616}\"}" ;;
esac
EOF
  chmod +x "$TEST_DIR/bin/rex"
  export PATH="$TEST_DIR/bin:$PATH"
  export REX_BLOCK=block:b1
  export CLAUDE_SESSIONS_META_DIR="$TEST_DIR/sessions"
  export REX_PANE_NAME_FOREGROUND=1
  echo shell > "$TEST_DIR/pane_label"
}

teardown() {
  rm -rf "$TEST_DIR"
}

pane_named() { grep '^block rename' "$CALLS" | sed 's/^block rename block:b1 //'; }
tab_named() { grep '^window rename' "$CALLS" | sed 's/^window rename -s block:b1 window:w1 //'; }

registry() { # sessionId cwd name nameSource kind
  printf '{"pid":1,"sessionId":"%s","cwd":"%s","name":"%s","nameSource":"%s","kind":"%s"}\n' \
    "$1" "$2" "$3" "$4" "$5" > "$TEST_DIR/sessions/1.json"
}

hook_input() { printf '{"session_id":"%s","cwd":"/somewhere/else"}' "$1"; }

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
  export REX_STUB_TAB_LABEL=plimsoll
  run "$REX_PANE_NAME" second
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "second" ]
  [ -z "$(tab_named)" ]
}

@test "a tab named after this pane follows the pane's rename" {
  echo agent-rig > "$TEST_DIR/pane_label"
  export REX_STUB_TAB_LABEL=agent-rig
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ "$(tab_named)" = "catch-up" ]
}

@test "a tab named after another pane keeps its name when this pane renames" {
  echo agent-rig > "$TEST_DIR/pane_label"
  export REX_STUB_TAB_LABEL=plimsoll
  run "$REX_PANE_NAME" catch-up
  [ "$status" -eq 0 ]
  [ "$(pane_named)" = "catch-up" ]
  [ -z "$(tab_named)" ]
}

@test "outside Rex it does nothing" {
  unset REX_BLOCK
  run "$REX_PANE_NAME" anything
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "no window found for the block: the pane is still named, the tab is not" {
  export REX_STUB_NO_WINDOW=1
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

@test "without the foreground switch the rename still happens, detached" {
  unset REX_PANE_NAME_FOREGROUND
  run "$REX_PANE_NAME" later
  [ "$status" -eq 0 ]
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -n "$(tab_named)" ] && break; sleep 0.1; done
  [ "$(pane_named)" = "later" ]
  [ "$(tab_named)" = "later" ]
}
