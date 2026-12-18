---
name: rexr
description: "Rex moves for Claude: spawn another Claude in a new pane or tab, hand this session's work to a successor (takeover), run a long command in a pane beside you (watch), or find and close dead panes (tidy). Use before any `rex run` or `rex split` that starts a program, so the new pane doesn't die on `command not found`. Invoked as /rexr [spawn|takeover|watch|tidy]. Adds to the /rex guide; it does not replace it."
allowed-tools: Bash
---

# rexr — Rex moves for Claude

The general Rex commands are in /rex. This skill adds what Claude keeps getting
wrong, plus four moves. With no argument, work out the move from the request.
If it's still unclear, ask.

## Rules for every move

**Pass `--interactive` to `rex run` and `rex split`** when they start anything
that isn't in the base system. Rex runs a COMMAND with the login shell's
environment (`.zshenv`, `.zprofile`) and **not** `.zshrc`. On chrismo's
machines, `.zshrc` is what puts these on `PATH`:

- `~/.local/bin`: `claude`, `bash5` and everything agent-rig installs
- the asdf shims: node, ruby, and the `super` that `.tool-versions` pins

Without the flag, the pane prints `zsh:1: command not found: claude`, even
though `type claude` works in your own Bash. The /rex guide's example
`rex run -c "$project_dir" -- claude` leaves out the flag. Don't copy it as
written.

Two things that don't fix it:

- **`--env PATH`**: tried on 2026-12-17, and the pane still couldn't find
  `claude`. The cause wasn't investigated.
- **An absolute path to `claude`**: Claude starts, but with the login `PATH`,
  and its hooks fail without telling you. They call `rex-pane-name` and
  `bash5` by bare name, and `|| true` hides the `command not found`. On
  2026-12-17 a Claude launched this way never got its tab renamed, and its own
  bats runs failed with exit code 127.

**Check whether you were launched this way yourself.** If
`command -v bash5` finds nothing in your own Bash, you were. Tell chrismo, and
put `$HOME/.local/bin` at the front of `PATH` for any command that runs repo scripts or tests.

**Always check the launch.** `rex run` and `rex split` return before the
program is running. Take the `block:...` ID from `--json`, wait, then read the
pane:

```bash
sleep 15; rex capture -b "$new_block" --trim | tail -20
```

If a program fails quickly, Rex keeps its pane open so the error stays
readable. That pane runs nothing and accepts no input. Close it with
`rex block close "$new_block"` before trying again.

**Pass context in a file, not in the prompt.** Write the brief to your
scratchpad and give the new Claude a one-line prompt with its absolute path.

## spawn: start a new Claude beside this one

For parallel or side work, where this session carries on with its own task.

1. Write the brief:
   - the ask, in chrismo's words
   - what's observed versus what's only a theory
   - the files to read first
   - what's out of scope
   - where the work came from (this session, and its tab label)
2. Launch it:

   ```bash
   # a split in this tab
   rex split -b "$REX_BLOCK" --split=right --label NAME --interactive --json -c "$dir" -- \
     claude -n NAME "Read $brief and get caught up, then do the work it describes."
   # or a new tab: rex run with the same flags, without -b/--split
   ```

   `NAME` is short and kebab-case, and becomes both the pane label and the
   Claude session name. Add `--focus=false` if chrismo should stay where they
   are.
3. Check the launch (see above), then tell chrismo the label and the block ID.

## takeover: hand this session's work to a successor

For when the context is getting long, the work moves to another repo or
worktree, or chrismo asks for a fresh start.

1. Write a **full handoff**, because the successor knows nothing:
   - the ask, and the decisions chrismo has made (so they aren't relitigated)
   - what's done, committed or not
   - what's observed versus theory
   - what's left, in order
   - open questions for chrismo
   - files and commands that matter
2. Launch the successor as in spawn: a split in this tab by default, or a new
   tab if chrismo asks. Tell it in the prompt that it's a takeover and that
   chrismo is its contact.
3. Check that it started and has read the brief: its capture should show it
   reading the file.
4. **Don't close your own pane.** Closing it kills this session mid-reply.
   Stop work, and give chrismo the close command to run once they're
   satisfied:

   ```bash
   rex block close <this session's $REX_BLOCK>
   ```

## watch: run a long command beside you

For test suites, dev servers, `tail -f` and builds: anything chrismo should see
live, and that Claude shouldn't block its own Bash on.

```bash
rex split -b "$REX_BLOCK" --split=below --ratio 30 --focus=false --keep-open \
  --label NAME --interactive --json -- make test
```

- `--keep-open` keeps the output after the command exits. Without it, a
  command that succeeds closes its pane and the output is gone.
- Read it later with `rex capture -b "$block" --trim | tail -40`.
- To be told when it exits, run the same `rex split` with `--wait` in a
  background Bash call. Rex returns the command's exit status.
- Close the pane when nobody needs it any more.

## tidy: find and close dead panes

A dead pane is one Rex kept open after its program exited: it has a
`last_exit` and no `child`. List the dead panes in this session:

```bash
for b in $(rex block ls -q --short=false); do
  p=$(rex block call -b "$b" process 2>/dev/null) || continue
  [[ "$p" == *'"child"'* ]] && continue
  echo "$b $(rex block inspect "$b" --json 2>/dev/null | grep -m1 '"label"')"
done
```

Show chrismo the list, including the last lines of each pane's
`rex capture`, before closing anything. A dead pane may still hold an error
chrismo wants to read. Close the ones they agree to with
`rex block close ID...`. A pane chrismo named by hand may be dead on purpose.

To rename a pane and its tab by hand, run `rex-pane-name NAME`. It follows the
same rules as the automatic renames (see `terminal/REX.md`).
