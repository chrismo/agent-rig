#!/usr/bin/env bats

setup() {
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude" TZ=America/Chicago
  export AGENT_USAGE_NOW=2026-12-23T12:00:00-06:00
  export PI_CODING_AGENT_DIR="$BATS_TEST_TMPDIR/pi"
  unset PI_CODING_AGENT_SESSION_DIR
  PROJECT="$CLAUDE_CONFIG_DIR/projects/-Users-me-app"
  mkdir -p "$PROJECT"
}

# reply FILE ID TIMESTAMP MODEL USAGE_JSON: one assistant line, in session s1.
reply() {
  mkdir -p "$(dirname "$PROJECT/$1")"
  printf '{"type":"assistant","timestamp":"%s","sessionId":"s1","cwd":"/Users/me/app","message":{"id":"%s","model":"%s","usage":%s}}\n' \
    "$3" "$2" "$4" "$5" >> "$PROJECT/$1"
}

# pi_reply FILE ID MODEL USAGE_JSON: one assistant line, today, in pi session p1.
pi_reply() {
  local file="${PI_CODING_AGENT_SESSION_DIR:-$PI_CODING_AGENT_DIR/sessions}/--Users-me-web--/$1"
  if [ ! -f "$file" ]; then
    mkdir -p "$(dirname "$file")"
    echo '{"type":"session","version":3,"id":"p1","timestamp":"2026-12-23T14:00:00Z","cwd":"/Users/me/web"}' > "$file"
  fi
  printf '{"type":"message","id":"%s","timestamp":"2026-12-23T15:00:00Z","message":{"role":"assistant","model":"%s","usage":%s}}\n' \
    "$2" "$3" "$4" >> "$file"
}

usage() {
  run "$BATS_TEST_DIRNAME/agent-usage"
  echo "$output"
  [ "$status" -eq 0 ]
}

has() { grep -qxF -- "$(printf "$1")" <<<"$output"; }

M='{"output_tokens":1000000}'

@test "each kind of token has its own price" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 '{"input_tokens":1000000}'
  reply s1.jsonl b 2026-12-22T15:00:00Z claude-opus-5-6 '{"output_tokens":1000000}'
  reply s1.jsonl c 2026-12-21T15:00:00Z claude-opus-5-6 '{"cache_read_input_tokens":1000000}'
  reply s1.jsonl d 2026-12-20T15:00:00Z claude-opus-5-6 '{"cache_creation_input_tokens":1000000,"cache_creation":{"ephemeral_5m_input_tokens":1000000}}'
  reply s1.jsonl e 2026-12-19T15:00:00Z claude-opus-5-6 '{"cache_creation_input_tokens":1000000,"cache_creation":{"ephemeral_1h_input_tokens":1000000}}'
  reply s1.jsonl f 2026-12-18T15:00:00Z claude-opus-5-6 '{"server_tool_use":{"web_search_requests":100}}'
  usage
  has 'day\t2026-12-23\tWed\t4.0000'
  has 'day\t2026-12-22\tTue\t20.0000'
  has 'day\t2026-12-21\tMon\t0.2000'
  has 'day\t2026-12-20\tSun\t5.0000'
  has 'day\t2026-12-19\tSat\t8.0000'
  has 'day\t2026-12-18\tFri\t1.0000'
}

@test "a cache write with no duration breakdown is priced as 5 minutes" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 '{"cache_creation_input_tokens":1000000}'
  usage
  has 'day\t2026-12-23\tWed\t5.0000'
}

@test "models are priced separately, dated IDs and fast mode included" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-fable-5-2 "$M"
  reply s1.jsonl b 2026-12-22T15:00:00Z claude-haiku-4-5-20251001 "$M"
  reply s1.jsonl c 2026-12-21T15:00:00Z claude-opus-5-5 '{"output_tokens":1000000,"speed":"fast"}'
  usage
  has 'day\t2026-12-23\tWed\t40.0000'
  has 'day\t2026-12-22\tTue\t5.0000'
  has 'day\t2026-12-21\tMon\t40.0000'
}

@test "Haiku 5.5 costs more once the prompt passes 100k, cached tokens counted" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-haiku-5-5 '{"cache_read_input_tokens":100000,"output_tokens":1000000}'
  reply s1.jsonl b 2026-12-22T15:00:00Z claude-haiku-5-5 '{"input_tokens":1,"cache_read_input_tokens":100000,"output_tokens":1000000}'
  usage
  has 'day\t2026-12-23\tWed\t0.5010'
  has 'day\t2026-12-22\tTue\t2.5050'
}

@test "a reply written several times counts once, with its last usage" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 '{"output_tokens":5}'
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  reply copy.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  usage
  has 'day\t2026-12-23\tWed\t20.0000'
}

@test "days are local, and there are always seven, oldest first" {
  reply s1.jsonl a 2026-12-23T03:00:00Z claude-opus-5-6 "$M"
  usage
  [ "$(grep -c '^day' <<<"$output")" -eq 7 ]
  [ "${lines[0]}" = "$(printf 'day\t2026-12-17\tThu\t0.0000')" ]
  has 'day\t2026-12-22\tTue\t20.0000'
}

@test "replies older than the seven days are left out" {
  reply s1.jsonl a 2026-12-16T18:00:00Z claude-opus-5-6 "$M"
  usage
  [ "$(grep -c '^session' <<<"$output")" -eq 0 ]
}

@test "a session has today, the week, its project and its latest name, subagents included" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  printf '{"type":"custom-title","customTitle":"old","sessionId":"s1"}\n{"type":"custom-title","customTitle":"fix-login","sessionId":"s1"}\n' >> "$PROJECT/s1.jsonl"
  reply s1/subagents/agent-x.jsonl b 2026-12-21T15:00:00Z claude-opus-5-6 "$M"
  usage
  has 'session\t20.0000\t40.0000\tclaude\tapp\tfix-login\ts1'
  [ "$(grep -c '^session' <<<"$output")" -eq 1 ]
}

@test "a session without a name has an empty one" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  usage
  has 'session\t20.0000\t20.0000\tclaude\tapp\t\ts1'
}

@test "a running session without a title goes by its name in the session list" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  mkdir -p "$CLAUDE_CONFIG_DIR/sessions"
  echo '{"sessionId":"s1","name":"app-7c"}' > "$CLAUDE_CONFIG_DIR/sessions/123.json"
  echo '{"sess' > "$CLAUDE_CONFIG_DIR/sessions/124.json"
  usage
  has 'session\t20.0000\t20.0000\tclaude\tapp\tapp-7c\ts1'
}

@test "a model without a price is reported, not counted as free" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-next-9 "$M"
  reply s1.jsonl b 2026-12-23T15:00:00Z '<synthetic>' '{"output_tokens":0}'
  usage
  has 'unpriced\tclaude-next-9\t1'
  [ "$(grep -c '^unpriced' <<<"$output")" -eq 1 ]
}

@test "a line cut off mid-write is skipped" {
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  printf '{"type":"assistant","message":{"us' >> "$PROJECT/s1.jsonl"
  usage
  has 'day\t2026-12-23\tWed\t20.0000'
}

@test "no transcripts at all is seven empty days" {
  rm -rf "$CLAUDE_CONFIG_DIR"
  usage
  [ "${#lines[@]}" -eq 7 ]
}

@test "pi sessions count too, at the cost pi saved, with their latest name" {
  pi_reply a.jsonl m1 openai/gpt-9 '{"input":10,"output":10,"cacheRead":0,"cacheWrite":0,"cost":{"total":1.5}}'
  echo '{"type":"session_info","id":"n1","timestamp":"2026-12-23T15:00:00Z","name":"Fix  the\tnav"}' >> "$PI_CODING_AGENT_DIR/sessions/--Users-me-web--/a.jsonl"
  reply s1.jsonl a 2026-12-23T15:00:00Z claude-opus-5-6 "$M"
  usage
  has 'day\t2026-12-23\tWed\t21.5000'
  has 'session\t1.5000\t1.5000\tpi\tweb\tFix the nav\tp1'
}

@test "a pi reply copied into a forked session counts once" {
  pi_reply a.jsonl m1 openai/gpt-9 '{"output":10,"cost":{"total":1.5}}'
  pi_reply b.jsonl m1 openai/gpt-9 '{"output":10,"cost":{"total":1.5}}'
  usage
  has 'day\t2026-12-23\tWed\t1.5000'
}

@test "a Claude model pi has no price for is priced here, whatever the provider calls it" {
  pi_reply a.jsonl m1 anthropic/claude-opus-5-6 '{"input":1000000,"output":0,"cacheRead":0,"cacheWrite":0,"cost":{"total":0}}'
  pi_reply a.jsonl m2 us.anthropic.claude-opus-5-20260101-v1:0 '{"input":0,"output":0,"cacheRead":1000000,"cacheWrite":2000000,"cacheWrite1h":1000000,"cost":{"total":0}}'
  usage
  has 'day\t2026-12-23\tWed\t20.7500'
}

@test "a pi model with tokens and no price is reported, a failed call is not" {
  pi_reply a.jsonl m1 local/llama '{"input":5,"output":5,"cost":{"total":0}}'
  pi_reply a.jsonl m2 gemini-9 '{"input":0,"output":0,"cost":{"total":0}}'
  usage
  has 'unpriced\tlocal/llama\t1'
  [ "$(grep -c '^unpriced' <<<"$output")" -eq 1 ]
}

@test "pi sessions are found where PI_CODING_AGENT_SESSION_DIR says" {
  export PI_CODING_AGENT_SESSION_DIR="$BATS_TEST_TMPDIR/elsewhere"
  pi_reply a.jsonl m1 openai/gpt-9 '{"output":10,"cost":{"total":1.5}}'
  usage
  has 'day\t2026-12-23\tWed\t1.5000'
}
