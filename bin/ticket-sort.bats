#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# Test suite for bin/ticket-sort, the ticket front for vs.
#
# Black-box: every test runs the script as a process, so it pins down what
# ticket-sort does, not how vs does it. vs has its own unit tests for the
# engine (~/modev/vs/tests). Answers come from TS_INPUT, the UI goes to
# stderr and the ranking to stdout.

TS="$BATS_TEST_DIRNAME/ticket-sort"

setup() {
  command -v vs >/dev/null || {
    echo "vs is not on PATH - run ~/modev/vs/install.sh" >&2
    return 1
  }
  # Per-test store, so no test can read or write the real one.
  export TS_COMPARISONS_FILE="$BATS_TEST_TMPDIR/comparisons.json"
  export TS_TODAY=2026-07-27
}

run_sort() {
  local answers="$1"; shift
  printf '%s\n' "$answers" > "$BATS_TEST_TMPDIR/answers"
  TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" full "$@" < "$BATS_TEST_TMPDIR/tickets"
}

three_tickets() {
  cat > "$BATS_TEST_TMPDIR/tickets" <<'EOF'
{"id":"A","title":"alpha"}
{"id":"B","title":"bravo"}
{"id":"C","title":"charlie"}
EOF
}

five_tickets() {
  cat > "$BATS_TEST_TMPDIR/tickets" <<'EOF'
{"id":"A","title":"alpha"}
{"id":"B","title":"bravo"}
{"id":"C","title":"charlie"}
{"id":"D","title":"delta"}
{"id":"E","title":"echo"}
EOF
}

# ── command line ──────────────────────────────────────────────────────────────

@test "help prints the usage" {
  run "$TS" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *'prune    forget comparisons for input tickets with finished statuses.'* ]]
}

@test "no command is a usage error" {
  run "$TS"
  [ "$status" -eq 2 ]
}

@test "an unknown command is a usage error" {
  run --separate-stderr "$TS" sort
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"unknown command"* ]]
}

@test "--top rejects a non-positive count" {
  three_tickets
  run --separate-stderr run_sort $'1' --top 0
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"--top"* ]]
}

@test "show rejects a non-positive count" {
  three_tickets
  run run_sort $'1' --show 0
  [ "$status" -eq 2 ]
}

# ── input ─────────────────────────────────────────────────────────────────────

@test "a JSON array and NDJSON both load" {
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"}]' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort 'l'
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 2 ]
  printf '%s\n' '{"id":"A","title":"a"}' '{"id":"B","title":"b"}' > "$BATS_TEST_TMPDIR/tickets"
  rm -f "$TS_COMPARISONS_FILE"
  run --separate-stderr run_sort 'l'
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 2 ]
}

@test "empty input is an error" {
  : > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort ''
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no tickets"* ]]
}

@test "input that is not JSON is an error" {
  echo 'not json' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort ''
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"JSON"* ]]
}

@test "-f reads tickets from a file" {
  three_tickets
  printf '1\n1\n1\n1\n' > "$BATS_TEST_TMPDIR/answers"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" full -f "$BATS_TEST_TMPDIR/tickets" < /dev/null
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
}

# ── the card ──────────────────────────────────────────────────────────────────
# Shown on stderr with each question; q after the first one keeps it short.

card() {
  printf '%s\n' "$1" '{"id":"Z","title":"zulu"}' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort 'q'
  printf '%s' "$stderr"
}

@test "the card shows every ticket field" {
  run card '{"id":"ENG-1","title":"thing","priority":"High","status":"Todo","project":"P","labels":["x","y"]}'
  [[ "$output" == *"ENG-1"* ]] || false
  [[ "$output" == *"thing"* ]] || false
  [[ "$output" == *"High"* ]] || false
  [[ "$output" == *"Todo"* ]] || false
  [[ "$output" == *"x, y"* ]]
}

@test "the card counts down to a future due date" {
  run card '{"id":"A","title":"a","due":"2026-08-01"}'
  [[ "$output" == *"2026-08-01 (in 5d)"* ]]
}

@test "the card flags a past due date as overdue" {
  run card '{"id":"A","title":"a","due":"2026-07-24"}'
  [[ "$output" == *"OVERDUE 3d"* ]]
}

@test "the card flags an SLA breaching today" {
  run card '{"id":"A","title":"a","sla":"2026-07-27T17:00:00.000Z"}'
  [[ "$output" == *"2026-07-27 DUE TODAY"* ]]
}

@test "the card leaves a deadline that is not a date as written" {
  run card '{"id":"A","title":"a","sla":"whenever"}'
  [[ "$output" == *"whenever"* ]]
}

@test "the card shows a missing or null field as a dash" {
  run card '{"id":"A","title":"a","due":null}'
  [[ "$output" == *"—"* ]]
}

@test "the card asks the ticket question and gives the blocked-work hint" {
  run card '{"id":"A","title":"a"}'
  [[ "$output" == *"Which should be worked next?"* ]] || false
  [[ "$output" == *"rank them as if you COULD work them today"* ]]
}

@test "ol opens the left ticket's url and asks again" {
  printf '%s\n' '{"id":"A","title":"a","url":"https://example.test/A"}' \
    '{"id":"B","title":"b","url":"https://example.test/B"}' > "$BATS_TEST_TMPDIR/tickets"
  printf '#!/bin/sh\necho "$1" > "%s/opened"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/opener"
  chmod +x "$BATS_TEST_TMPDIR/opener"
  export TS_OPEN="$BATS_TEST_TMPDIR/opener"
  run --separate-stderr run_sort $'ol\nl'
  [ "$status" -eq 0 ]
  local left
  left=$(grep -o '\[l\] [AB]' <<< "$stderr" | head -1 | cut -c5)
  [ "$(cat "$BATS_TEST_TMPDIR/opened")" = "https://example.test/$left" ]
  [[ "$stderr" == *"choice?"* ]]
}

@test "a ticket without a url opens on the workspace" {
  printf '%s\n' '{"id":"A","title":"a"}' '{"id":"B","title":"b"}' > "$BATS_TEST_TMPDIR/tickets"
  printf '#!/bin/sh\necho "$1" > "%s/opened"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/opener"
  chmod +x "$BATS_TEST_TMPDIR/opener"
  printf 'or\nl\n' > "$BATS_TEST_TMPDIR/answers"
  run --separate-stderr env TS_OPEN="$BATS_TEST_TMPDIR/opener" TS_WORKSPACE=acme \
    TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$(cat "$BATS_TEST_TMPDIR/opened")" == https://linear.app/acme/issue/* ]]
}

# ── full ──────────────────────────────────────────────────────────────────────

@test "end to end ranks by the answers given" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1'
  [ "$status" -eq 0 ]
  [[ "$output" == *"A"* ]] || false
  [[ "$output" == *"B"* ]] || false
  [[ "$output" == *"C"* ]] || false
  [ "$(grep -c . <<< "$output")" -eq 3 ]
}

@test "end to end emits JSON with --json" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1' --json
  [ "$status" -eq 0 ]
  echo "$output" | jq -e 'length == 3' > /dev/null
  echo "$output" | jq -e '.[0].rank == 1' > /dev/null
}

@test "end to end quits cleanly on q" {
  three_tickets
  run --separate-stderr run_sort $'q'
  [ "$status" -eq 130 ]
  [[ "$stderr" == *"aborted"* ]]
}

@test "running out of answers aborts rather than guessing" {
  three_tickets
  : > "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/empty" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 130 ]
  [[ "$stderr" == *"aborted"* ]]
}

@test "meh answers every comparison and still ranks" {
  three_tickets
  run --separate-stderr run_sort $'m\nm\nm\nm\nm'
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
  [[ "$stderr" == *"coin flip"* ]]
}

@test "a bulk answer settles the rest of the pass" {
  five_tickets
  run --separate-stderr run_sort $'rt\nl\nl\nl\nl\nl\nl\nl\nl\nl'
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"settled by t/b"* ]]
}

@test "--demo runs without external input" {
  run --separate-stderr env TS_COMPARISONS_FILE=none "$TS" report --demo
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 12 ]
}

@test "--top prints only the ranked head" {
  five_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1' --top 2
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 2 ]
}

@test "show lists more rows than --top ranked" {
  five_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1' --top 2 --show 5
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 5 ]
}

@test "show smaller than --top does not shrink the ranked head" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1\n1' --top 2 --show 1
  [ "$status" -eq 0 ]
  [ "$(grep -cE '^ *[0-9]+\.' <<< "$output")" -eq 2 ]
}

@test "show with --json marks unranked rows with a null rank" {
  five_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1\n1' --top 2 --show 5 --json
  [ "$status" -eq 0 ]
  # Every rank is null or its own position - never a renumbering.
  [ "$(jq 'length' <<< "$output")" -eq 5 ]
  [ "$(jq '[to_entries[] | select(.value.rank != null and .value.rank != .key + 1)] | length' <<< "$output")" -eq 0 ]
  [ "$(jq -r '.[0].rank' <<< "$output")" = "1" ]
  [ "$(jq -r '.[1].rank' <<< "$output")" = "2" ]
}

@test "show without --top is just a longer ranked list" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1\n1' --show 3
  [ "$status" -eq 0 ]
  [ "$(grep -cE '^ *[0-9]+\.' <<< "$output")" -eq 3 ]
}

@test "--top with --json emits only the ranked head" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1' --top 1 --json
  [ "$status" -eq 0 ]
  echo "$output" | jq -e 'length == 1' > /dev/null
  echo "$output" | jq -e '.[0].rank == 1' > /dev/null
}

@test "--top larger than the list falls back to a full ranking" {
  three_tickets
  run --separate-stderr run_sort $'1\n1\n1\n1\n1' --top 99
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
}

@test "--top never asks the same question twice" {
  cat > "$BATS_TEST_TMPDIR/tickets" <<'EOF'
{"id":"A","title":"alpha"}
{"id":"B","title":"bravo"}
{"id":"C","title":"charlie"}
{"id":"D","title":"delta"}
{"id":"E","title":"echo"}
{"id":"F","title":"foxtrot"}
EOF
  # As many answers as distinct pairs; a repeat would run the input dry.
  run --separate-stderr run_sort "$(printf '1\n%.0s' {1..15})" --top 3
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
}

@test "single ticket needs no comparisons" {
  echo '{"id":"A","title":"alpha"}' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort ''
  [ "$status" -eq 0 ]
  [[ "$output" == *"A"* ]]
}

# ── the comparison store ──────────────────────────────────────────────────────

@test "an answer is in the store in the bash format" {
  printf '%s\n' '{"id":"B","title":"b"}' '{"id":"A","title":"a"}' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_sort 'r'
  [ "$status" -eq 0 ]
  # Key sorted whichever side each landed on; the winner is the right-hand one.
  local right
  right=$(grep -o '\[r\] [AB]' <<< "$stderr" | head -1 | cut -c5)
  [ "$(jq -r '.["A|B"].w' "$TS_COMPARISONS_FILE")" = "$right" ]
  [[ "$(jq -r '.["A|B"].at' "$TS_COMPARISONS_FILE")" == 20*Z ]]
}

@test "a killed run keeps the answers it already had" {
  local cache="$BATS_TEST_TMPDIR/killed.json"
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"},{"id":"C","title":"c"},{"id":"D","title":"d"}]' \
    > "$BATS_TEST_TMPDIR/tickets"
  mkfifo "$BATS_TEST_TMPDIR/feed"
  # Answer twice, then stall so the process is alive to be killed.
  ( printf 'l\n'; sleep 0.3; printf 'l\n'; sleep 30 ) > "$BATS_TEST_TMPDIR/feed" &
  local feeder=$!
  TS_COMPARISONS_FILE="$cache" TS_INPUT="$BATS_TEST_TMPDIR/feed" \
    "$TS" full < "$BATS_TEST_TMPDIR/tickets" >/dev/null 2>&1 &
  local sorter=$!
  sleep 1.5
  kill -9 "$sorter" 2>/dev/null || true
  kill "$feeder" 2>/dev/null || true
  wait 2>/dev/null || true
  [ -f "$cache" ]
  [ "$(jq 'length' "$cache")" -ge 1 ]
}

@test "a store it cannot write stops the run instead of losing answers" {
  # The session file sits beside the store, so either write can be the one
  # that fails first; what matters is that the run stops and says so.
  three_tickets
  mkdir "$BATS_TEST_TMPDIR/ro"
  echo '{}' > "$BATS_TEST_TMPDIR/ro/store.json"
  chmod 555 "$BATS_TEST_TMPDIR/ro"
  export TS_COMPARISONS_FILE="$BATS_TEST_TMPDIR/ro/store.json"
  run --separate-stderr run_sort $'1\n1\n1\n1\n1'
  chmod 755 "$BATS_TEST_TMPDIR/ro"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Permission denied"* ]]
  [ "$(cat "$BATS_TEST_TMPDIR/ro/store.json")" = "{}" ]
}

@test "an unreadable store is an error, not an empty one" {
  three_tickets
  echo 'not json at all' > "$TS_COMPARISONS_FILE"
  run --separate-stderr run_sort $'1\n1\n1\n1\n1'
  [ "$status" -ne 0 ]
  [ "$(cat "$TS_COMPARISONS_FILE")" = "not json at all" ]
}

@test "a re-run reuses cached comparisons instead of asking" {
  printf '%s\n' '[{"id":"A-1","title":"one"},{"id":"A-2","title":"two"}]' > "$BATS_TEST_TMPDIR/tickets"
  run_sort 'l' >/dev/null 2>&1
  : > "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/empty" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$output" == *"A-1"* ]]
}

@test "a hand-edited comparison is honored on the next run" {
  printf '%s\n' '[{"id":"X-1","title":"one"},{"id":"X-2","title":"two"}]' > "$BATS_TEST_TMPDIR/tickets"
  echo '{"X-1|X-2":{"w":"X-2","at":"2026-07-01T00:00:00Z"}}' > "$TS_COMPARISONS_FILE"
  : > "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/empty" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$(head -1 <<< "$output")" == *"X-2"* ]] || false
  [[ "$stderr" == *"1 answer reused"* ]]
}

@test "a contradiction leaves a usable order, not a cycle" {
  cat > "$TS_COMPARISONS_FILE" <<'EOF'
{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"},
 "B|C":{"w":"B","at":"2026-07-02T00:00:00Z"},
 "A|C":{"w":"C","at":"2026-07-28T00:00:00Z"}}
EOF
  three_tickets
  : > "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/empty" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
  # Today's comparison is the one that survived, so C outranks A.
  local c_line a_line
  c_line=$(grep -n ' C ' <<< "$output" | cut -d: -f1)
  a_line=$(grep -n ' A ' <<< "$output" | cut -d: -f1)
  [ "$c_line" -lt "$a_line" ]
}

@test "derived pairs are not written back to the store" {
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"},"B|C":{"w":"B","at":"2026-07-02T00:00:00Z"}}' \
    > "$TS_COMPARISONS_FILE"
  three_tickets
  : > "$BATS_TEST_TMPDIR/empty"
  run --separate-stderr env TS_INPUT="$BATS_TEST_TMPDIR/empty" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 2 ]
}

@test "the store defaults to the XDG state dir" {
  printf '%s\n' '{"id":"A","title":"a"}' '{"id":"B","title":"b"}' > "$BATS_TEST_TMPDIR/tickets"
  printf 'l\n' > "$BATS_TEST_TMPDIR/answers"
  run --separate-stderr env -u TS_COMPARISONS_FILE XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" \
    TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/state/ticket-sort/comparisons.json" ]
}

@test "the store falls back to ~/.local/state without XDG_STATE_HOME" {
  printf '%s\n' '{"id":"A","title":"a"}' '{"id":"B","title":"b"}' > "$BATS_TEST_TMPDIR/tickets"
  printf 'l\n' > "$BATS_TEST_TMPDIR/answers"
  run --separate-stderr env -u TS_COMPARISONS_FILE -u XDG_STATE_HOME HOME="$BATS_TEST_TMPDIR/home" \
    TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/home/.local/state/ticket-sort/comparisons.json" ]
}

@test "TS_COMPARISONS_FILE=none disables persistence" {
  three_tickets
  cd "$BATS_TEST_TMPDIR"
  run --separate-stderr env TS_COMPARISONS_FILE=none TS_INPUT=<(printf '1\n1\n1\n1\n1\n') \
    "$TS" full < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ ! -e none ]
  [ ! -e "$BATS_TEST_TMPDIR/comparisons.json" ]
}

# ── resuming ──────────────────────────────────────────────────────────────────

@test "a quit full run resumes where it stopped" {
  five_tickets
  run --separate-stderr run_sort $'l\nl\nq'
  [ "$status" -eq 130 ]
  run --separate-stderr run_sort "$(printf 'l\n%.0s' {1..12})"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"resuming"* ]]
  [ "$(grep -c . <<< "$output")" -eq 5 ]
}

# ── place ─────────────────────────────────────────────────────────────────────

place_fixture() {
  # A > B > C in the store. D is a newcomer.
  cat > "$TS_COMPARISONS_FILE" <<'EOF'
{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"},
 "A|C":{"w":"A","at":"2026-07-01T00:00:00Z"},
 "B|C":{"w":"B","at":"2026-07-01T00:00:00Z"}}
EOF
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"},{"id":"C","title":"c"},{"id":"D","title":"d"}]' \
    > "$BATS_TEST_TMPDIR/tickets"
}

run_place() {
  printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/answers"
  shift
  TS_INPUT="$BATS_TEST_TMPDIR/answers" "$TS" place "$@" < "$BATS_TEST_TMPDIR/tickets"
}

@test "place refuses to run without stored comparisons" {
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"}]' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_place ''
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"full"* ]]
}

@test "place asks one question per newcomer when they lose the cut" {
  place_fixture
  run --separate-stderr run_place 'r' --top 2
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Done - 1 question."* ]]
}

@test "place rt settles subsequent newcomers against the same cut" {
  place_fixture
  jq '. + [{"id":"E","title":"e"}]' "$BATS_TEST_TMPDIR/tickets" > "$BATS_TEST_TMPDIR/more"
  mv "$BATS_TEST_TMPDIR/more" "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_place 'rt' --top 2
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Done - 1 question"* ]] || false
  [ "$(jq -r '.["B|D"].w' "$TS_COMPARISONS_FILE")" = "B" ]
  [ "$(jq -r '.["B|E"].w' "$TS_COMPARISONS_FILE")" = "B" ]
}

@test "place does not disturb the tickets already ranked" {
  place_fixture
  run --separate-stderr run_place 'r' --top 2
  [ "$status" -eq 0 ]
  [ "$(jq -r '.["A|B"].w' "$TS_COMPARISONS_FILE")" = "A" ]
}

@test "place records a losing newcomer as below the whole head" {
  place_fixture
  run --separate-stderr run_place 'r' --top 2
  [ "$status" -eq 0 ]
  run env "$TS" report --json < /dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[] | select(.id=="D") | .beats' <<< "$output")" = "0" ]
}

@test "place puts a winning newcomer into the head" {
  place_fixture
  run --separate-stderr run_place $'l\nl\nl' --top 2
  [ "$status" -eq 0 ]
  [[ "$(head -1 <<< "$output")" == *"D"* ]]
}

@test "place asks nothing when there are no newcomers" {
  place_fixture
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"},{"id":"C","title":"c"}]' \
    > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_place '' --top 2
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"nothing new"* ]]
}

@test "place says how many newcomers it found before asking" {
  place_fixture
  run --separate-stderr run_place 'r' --top 2
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"1 new"* ]]
}

@test "place asks at most one question per newcomer below the cut" {
  jq -n '[range(12) as $i | range($i+1; 12) as $j
          | {key: "R-\($i | tostring | if length < 2 then "0" + . else . end)|R-\($j | tostring | if length < 2 then "0" + . else . end)",
             value: {w: "R-\($i | tostring | if length < 2 then "0" + . else . end)", at: "2026-07-01T00:00:00Z"}}]
         | from_entries' > "$TS_COMPARISONS_FILE"
  jq -n '[(range(12) | "R-\(tostring | if length < 2 then "0" + . else . end)"), "NEW-1", "NEW-2", "NEW-3"]
         | map({id: ., title: .})' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_place "$(printf 'r\n%.0s' {1..20})" --top 5
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Done - 3 questions."* ]]
}

@test "an interrupted place resumes the insertion it was in (issue 26)" {
  # The store knows A > B. N beats the cut (B), then the run stops before
  # N vs A is answered. The next run must ask N vs A, not call N placed.
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"}}' > "$TS_COMPARISONS_FILE"
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"},{"id":"N","title":"n"}]' \
    > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr run_place 'l' --top 2
  [ "$status" -eq 130 ]
  run --separate-stderr run_place 'r' --top 2
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"[l] N"* ]] || false
  [[ "$stderr" == *"[r] A"* ]] || false
  [ "$(jq -r '.["A|N"].w' "$TS_COMPARISONS_FILE")" = "A" ]
}

# ── prune ─────────────────────────────────────────────────────────────────────
# Prune drops comparisons only for tickets the input SAYS are finished. Absence
# is never evidence: the input is usually a scoped query.

prune_fixture() {
  cat > "$TS_COMPARISONS_FILE" <<'EOF'
{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"},
 "A|C":{"w":"A","at":"2026-07-01T00:00:00Z"},
 "B|C":{"w":"B","at":"2026-07-01T00:00:00Z"},
 "C|D":{"w":"C","at":"2026-07-01T00:00:00Z"}}
EOF
}

prune_with() {
  printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/tickets"
  shift
  "$TS" prune "$@" < "$BATS_TEST_TMPDIR/tickets"
}

@test "prune drops comparisons for Done tickets" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Done"},{"id":"B","title":"b","status":"In Progress"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 2 ]
  [ "$(jq -r '.["A|B"] // "gone"' "$TS_COMPARISONS_FILE")" = "gone" ]
  [ "$(jq -r '.["B|C"].w' "$TS_COMPARISONS_FILE")" = "B" ]
}

@test "prune drops Canceled and Duplicated too" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Canceled"},{"id":"D","title":"d","status":"Duplicated"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 1 ]
  [ "$(jq -r '.["B|C"].w' "$TS_COMPARISONS_FILE")" = "B" ]
}

@test "prune NEVER drops a ticket merely absent from the input" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Done"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(jq -r '.["B|C"].w' "$TS_COMPARISONS_FILE")" = "B" ]
  [ "$(jq -r '.["C|D"].w' "$TS_COMPARISONS_FILE")" = "C" ]
}

@test "prune keeps unfinished and unrecognised statuses" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"In Review"},{"id":"B","title":"b","status":"Won'"'"'t Do"},{"id":"C","title":"c","status":"Almost Done"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 4 ]
}

@test "prune is case-insensitive on the status name" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"done"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 2 ]
}

@test "prune without --apply changes nothing" {
  prune_fixture
  local before
  before=$(cat "$TS_COMPARISONS_FILE")
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Done"}]'
  [ "$status" -eq 0 ]
  [ "$(cat "$TS_COMPARISONS_FILE")" = "$before" ]
  [[ "$stderr" == *"dry run"* ]] || false
  [[ "$stderr" == *"--apply"* ]]
}

@test "prune rejects the old --force spelling rather than writing" {
  prune_fixture
  local before
  before=$(cat "$TS_COMPARISONS_FILE")
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Done"}]' --force
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"unknown option"* ]] || false
  [ "$(cat "$TS_COMPARISONS_FILE")" = "$before" ]
}

@test "prune dry run reports what it would drop" {
  prune_fixture
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"Done"}]'
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"A"* ]] || false
  [[ "$stderr" == *"Done"* ]]
}

@test "prune backs the store up before writing" {
  prune_fixture
  run prune_with '[{"id":"A","title":"a","status":"Done"}]' --apply
  [ "$status" -eq 0 ]
  [ -f "$TS_COMPARISONS_FILE.bak" ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE.bak")" -eq 4 ]
}

@test "prune with nothing to drop leaves the store alone" {
  prune_fixture
  local before
  before=$(cat "$TS_COMPARISONS_FILE")
  run --separate-stderr prune_with '[{"id":"A","title":"a","status":"In Progress"}]' --apply
  [ "$status" -eq 0 ]
  [ "$(cat "$TS_COMPARISONS_FILE")" = "$before" ]
}

@test "prune requires input rather than reading the store" {
  prune_fixture
  run --separate-stderr "$TS" prune < /dev/null
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no tickets"* ]]
}

@test "TS_PRUNE_STATES overrides which statuses count as finished" {
  prune_fixture
  run --separate-stderr env TS_PRUNE_STATES="Shipped" \
    bash -c '"$1" prune --apply <<< "$2"' _ "$TS" '[{"id":"A","title":"a","status":"Shipped"}]'
  [ "$status" -eq 0 ]
  [ "$(jq 'length' "$TS_COMPARISONS_FILE")" -eq 2 ]
}

# ── report ────────────────────────────────────────────────────────────────────
# report ranks from the store alone and never asks. Tickets the store cannot
# separate are marked, not numbered.

report_fixture() {
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"},"B|C":{"w":"B","at":"2026-07-01T00:00:00Z"}}' \
    > "$TS_COMPARISONS_FILE"
}

@test "report needs no input at all" {
  report_fixture
  run --separate-stderr "$TS" report < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"A"* ]] || false
  [[ "$output" == *"C"* ]]
}

@test "report ranks every ticket the store knows about" {
  report_fixture
  run --separate-stderr "$TS" report < /dev/null
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 3 ]
  [[ "$(sed -n '1p' <<< "$output")" == *"A"* ]] || false
  [[ "$(sed -n '3p' <<< "$output")" == *"C"* ]]
}

@test "report on an empty store says so rather than printing nothing" {
  run --separate-stderr env TS_COMPARISONS_FILE="$BATS_TEST_TMPDIR/missing.json" "$TS" report < /dev/null
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no comparisons"* ]]
}

@test "report uses piped tickets for titles and scope" {
  report_fixture
  printf '%s\n' '[{"id":"A","title":"alpha title"},{"id":"B","title":"bravo title"}]' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr "$TS" report < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$output" == *"alpha title"* ]] || false
  [ "$(grep -c . <<< "$output")" -eq 2 ]
  [[ "$output" != *"C"* ]]
}

@test "report asks nothing" {
  report_fixture
  three_tickets
  run --separate-stderr env TS_INPUT=/dev/null "$TS" report < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"Which should be worked next"* ]]
}

@test "report orders by what the comparisons prove" {
  report_fixture
  printf '%s\n' '[{"id":"C","title":"c"},{"id":"A","title":"a"},{"id":"B","title":"b"}]' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr "$TS" report < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$(sed -n '1p' <<< "$output")" == *"A"* ]] || false
  [[ "$(sed -n '2p' <<< "$output")" == *"B"* ]] || false
  [[ "$(sed -n '3p' <<< "$output")" == *"C"* ]]
}

@test "report marks tickets the store cannot separate" {
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"}}' > "$TS_COMPARISONS_FILE"
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"},{"id":"C","title":"c"},{"id":"D","title":"d"}]' \
    > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr "$TS" report < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [[ "$output" == *"·"* ]]
}

@test "report respects --top" {
  report_fixture
  three_tickets
  run --separate-stderr "$TS" report --top 2 < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ "$(grep -c . <<< "$output")" -eq 2 ]
}

@test "report writes nothing to the store" {
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"}}' > "$TS_COMPARISONS_FILE"
  local before
  before=$(cat "$TS_COMPARISONS_FILE")
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"}]' > "$BATS_TEST_TMPDIR/tickets"
  run "$TS" report < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ "$(cat "$TS_COMPARISONS_FILE")" = "$before" ]
}

@test "report emits JSON with --json" {
  echo '{"A|B":{"w":"A","at":"2026-07-01T00:00:00Z"}}' > "$TS_COMPARISONS_FILE"
  printf '%s\n' '[{"id":"A","title":"a"},{"id":"B","title":"b"}]' > "$BATS_TEST_TMPDIR/tickets"
  run --separate-stderr "$TS" report --json < "$BATS_TEST_TMPDIR/tickets"
  [ "$status" -eq 0 ]
  [ "$(jq 'length' <<< "$output")" -eq 2 ]
  [ "$(jq -r '.[0].id' <<< "$output")" = "A" ]
  [ "$(jq -r '.[0].title' <<< "$output")" = "a" ]
}
