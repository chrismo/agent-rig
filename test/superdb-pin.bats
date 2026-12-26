#!/usr/bin/env bats
# Every script that runs super pins its superdb version, so a global asdf
# upgrade cannot change what it runs.
#
# Run with: bats test/superdb-pin.bats

ROOT="$BATS_TEST_DIRNAME/.."

super_scripts() {
  local f
  git -C "$ROOT" ls-files -- bin hooks statusline install.sh shell lib |
    while IFS= read -r f; do
      [[ "$f" == *.bats || "$f" == *.md || "$f" == *.json ]] && continue
      head -1 "$ROOT/$f" | grep -qE '^#!.*(bash|sh)' || [[ "$f" == *.sh ]] || continue
      grep -vE '^\s*#' "$ROOT/$f" | grep -qw super && echo "$f"
    done
}

@test "finds the scripts it is meant to police" {
  run super_scripts
  [[ "$output" == *"install.sh"* ]]
  [[ "$output" == *"bin/agent-read"* ]]
  [[ "$output" == *"statusline/plugins.d/2.10-context"* ]]
}

@test "each one exports ASDF_SUPERDB_VERSION before it first uses super" {
  local f pin first bad=()
  while IFS= read -r f; do
    pin=$(grep -nE '^\s*export ASDF_SUPERDB_VERSION=[0-9.]+\s*$' "$ROOT/$f" | head -1 | cut -d: -f1)
    first=$(grep -nvE '^\s*#' "$ROOT/$f" | grep -w super | grep -v ASDF_SUPERDB_VERSION | head -1 | cut -d: -f1)
    if [[ -z "$pin" ]] || ((pin > first)); then bad+=("$f"); fi
  done < <(super_scripts)
  ((${#bad[@]} == 0)) || { printf 'not pinned before first use: %s\n' "${bad[@]}"; false; }
}

@test "every pin is 0.6.0" {
  local pins
  pins=$(git -C "$ROOT" grep -E '^\s*export ASDF_SUPERDB_VERSION=' -- bin hooks statusline install.sh shell lib)
  [[ -n "$pins" ]]
  run grep -v '=0\.6\.0$' <<<"$pins"
  [[ -z "$output" ]] || { echo "$output"; false; }
}

@test "without super, the scripts say to install it with asdf" {
  local bare="$BATS_TEST_TMPDIR/bin" script
  mkdir -p "$bare" "$BATS_TEST_TMPDIR/home"
  printf '#!/bin/sh\n' > "$bare/pi"
  chmod +x "$bare/pi"
  for script in install.sh bin/pi-sync; do
    run env HOME="$BATS_TEST_TMPDIR/home" PATH="$bare:/usr/bin:/bin" "$BASH" "$ROOT/$script"
    [[ "$status" -eq 1 ]]
    [[ "$output" == *"asdf install superdb 0.6.0"* ]] || { echo "$script: $output"; false; }
  done
}
