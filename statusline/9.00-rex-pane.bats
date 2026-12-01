#!/usr/bin/env bats

# Test suite for the 9.00-rex-pane plugin.
#
# Prints nothing. When the session has a name, it hands the statusline input to
# rex-pane-name --claude, so a /rename reaches the Rex pane on the statusline
# refresh that follows it instead of waiting for the next prompt.

PLUGIN="$BATS_TEST_DIRNAME/plugins.d/9.00-rex-pane"

setup() {
  TEST_DIR="$(mktemp -d "$TMPDIR/rex-pane-test.XXXXXX")"
  INPUT="$TEST_DIR/input.json"
  CALLS="$TEST_DIR/calls"
  export CLAUDE_STATUS_INPUT="$INPUT"
  export REX_BLOCK=block:b1
  mkdir -p "$TEST_DIR/bin"
  cat > "$TEST_DIR/bin/rex-pane-name" <<EOF
#!/usr/bin/env bash
{ echo "\$*"; cat; } >> "$CALLS"
EOF
  chmod +x "$TEST_DIR/bin/rex-pane-name"
  export PATH="$TEST_DIR/bin:$PATH"
}

teardown() {
  rm -rf "$TEST_DIR"
}

@test "a named session hands its input to rex-pane-name --claude, printing nothing" {
  echo '{"session_id":"s1","session_name":"catch-up"}' > "$INPUT"
  run "$PLUGIN"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(head -1 "$CALLS")" = "--claude" ]
  grep -q '"session_id":"s1"' "$CALLS"
}

@test "an unnamed session leaves it to the hooks" {
  echo '{"session_id":"s1","session_name":null}' > "$INPUT"
  run "$PLUGIN"
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}

@test "outside Rex nothing runs" {
  unset REX_BLOCK
  echo '{"session_id":"s1","session_name":"catch-up"}' > "$INPUT"
  run "$PLUGIN"
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}

@test "without its own input file it does nothing, rather than read a shared one" {
  unset CLAUDE_STATUS_INPUT
  run "$PLUGIN"
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}
