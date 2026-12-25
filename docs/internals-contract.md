# The internals contract

agent-rig reads things Claude Code does not expose as a supported API. All of
it can change in a point release, without notice and without a changelog entry.

This file is the inventory of those assumptions. Each has an ID, and the same ID
names a test in [`bin/claude-contract.bats`](../bin/claude-contract.bats). The
suite is the executable half; this file is the half that says *why it matters*
and *what to do when it goes red*.

```bash
bats bin/claude-contract.bats
```

`hooks/internals-drift.sh` fires on SessionStart and tells you to run it
whenever the running version differs from `docs/verified-against`. It never
checks anything itself — Claude Code upgrades without running `install.sh`, so a
version change is simply the moment to look.

## Why a version bump is the trigger, not a failing assertion

An assertion can keep passing while the meaning underneath it changes. During
this work, `SendMessage`'s "there is no busy state" stayed literally true —
messages are never rejected for busyness — while the roster gained a visible
`status` field, which made the documented claim read as "no such field". Nothing
would have gone red. Only re-reading on a version change catches that class.

So: green suite plus a stale stamp means *unverified*, not *fine*.

## The assumptions

¹ `claude-tabs` was the only consumer of these and was deleted 2026-11-23.
Their tests still run, but a failure that touches nothing else breaks nothing in
this repo.

### A — peer messaging (source anchors)

Checked by grepping the installed binary's text with `bin/claude-src`, except A5,
which needs a real ref (see its row). Anchors are string literals, never identifiers: identifiers are re-mangled every build, so
asserting on one would fail for a rename that broke nothing.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| A1 | The `uds-messaging` subsystem exists | `consult` skill, [protocol doc](inter-claude-protocol.md) | Peer messaging was restructured. Re-read the module before trusting anything in the protocol doc. |
| A2 | Sessions advertise a socket via `messagingSocketPath` | reachability marking¹ | Reachability can no longer be read from the registry. Find the new field. |
| A3 | A session learns its own address from `CLAUDE_CODE_MESSAGING_SOCKET` | self-identification | Self-exclusion from rosters may break; find the new source. |
| A4 | Wire format is newline-delimited JSON (the logged `Inject messages` recipe) | any hand-written socket write | Direct socket injection is unsafe. Stop writing to sockets until re-derived. |
| A5 | Refs are `sha256("session:" + socket path)`, truncated. Checked against the ref `ListAgents` gave a live session, read back from its transcript; skips if none has called it on this build | offline ref computation (`claude-send`) | Every computed ref is wrong. Re-derive before using refs anywhere. |
| A6 | The `sendMessagePins` mechanism still exists | `consult` guidance on addressing | Pins are gone; name resolution works some other way entirely. Re-check the skill's addressing section. |
| A7 | Sockets live under `cc-socks` | protocol doc, any socket path building | Socket discovery paths are wrong. |

### B — the session registry

`~/.claude/sessions/<pid>.json`, one file per running session.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| B1 | The registry directory exists | `agent-read` | Session discovery is gone. Check whether it moved before rewriting anything. |
| B2 | Files are named `<pid>.json` | nothing¹ | The filename is how the PID is known. A rename breaks liveness checks. |
| B3 | Records carry `pid`, `sessionId`, `cwd`, `kind`, `status`, `startedAt` | `agent-read` name map | Whichever field vanished — `sessionId` is the worst, it's the transcript join. |
| B4 | `kind` ∈ `interactive\|bg\|daemon\|daemon-worker`, `status` ∈ `busy\|shell\|idle\|waiting` | status rendering¹ | A new value renders as garbage rather than crashing. Add it. |
| B5 | Records carry `name` and `nameSource` ∈ `user\|derived`; `/rename` and `--name` write `user` at once | `rex-pane-name` | Rex panes stop picking up `/rename` names and fall back to the directory. Find where the user-set name moved (the transcript's `agent-name` record held it before). |

### R — runtime activation

Everything above asserts that a mechanism is *present*. This group asserts it is
**running**, which is not the same thing and was not always true.

On 2026-08-08 cross-session messaging was off for newly started sessions for
part of the morning. Every A-series anchor stayed green the whole time — the
code was all in the bundle, it just wasn't activating. The gate is evaluated at
startup (`tengu_harbor_kite`, overridable with `CLAUDE_CODE_HARBOR_KITE`), so a
session can be on a build that fully supports messaging and still have no inbox.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| R1 | This session has a live inbox (`CLAUDE_CODE_MESSAGING_SOCKET` set, socket bound) | everything peer-related | Messaging did not activate for this session. Check the startup gate, not the bundle — the A-series will still be green. |
| R2 | Live sessions on the **installed** build are getting inboxes | new sessions | Newly started sessions come up with no inbox, even while this one still works. `CLAUDE_CODE_HARBOR_KITE=1` forces the gate open. |

R1 guards on `CLAUDE_CODE_SESSION_ID`, not on the messaging variable —
deliberately. Guarding on the messaging variable would make the test *skip*
in exactly the case it exists to catch.

R2 looks at the installed build rather than the running one because that is
what the next session will launch: R1 can stay green on a long-lived session
while every new one comes up dead.

### E — addressability (what `claude-send --ask` stands on)

`--ask` gets a reply by telling the peer to answer a `uds:` socket path. That is
the load-bearing assumption. Registration is a *separate*, opt-in capability
(`--register`) that makes the asking process visible on the roster; `--ask`
works without it.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| E4 | A `uds:` socket path is a valid `SendMessage` target — the tool prompt says to copy a `from` attribute as your `to` | **`claude-send --ask`** | `--ask` is dead: the peer has no way to answer a shell. Fall back to reading the peer's transcript for its reply. |
| E3 | Attribution is a text wrapper inside `message.content`, not a verified field | `--ask` reply parsing | The envelope moved. `--ask` prints protocol furniture, or nothing, instead of the answer. |
| E1 | The registry directory is writable by us | `--ask --register` only | `--register` must fail loudly rather than hang. Plain `--ask` is unaffected. |
| E2 | A roster entry needs only a live pid + an answering socket — no proof of being a real Claude | `--ask --register` only | Registration is being validated (signature, cookie, process identity). Drop `--register`; plain `--ask` keeps working. |

**E4 is the one that matters now.** It is what a reply rides on.

E2 is the one most likely to be *deliberately* closed off, since it is what lets
a non-Claude process pose as a peer — and closing it would be a reasonable
change, not a bug. It used to be load-bearing for `--ask`; it no longer is, so
losing it costs visibility, not function. Do not work around it.

### C — transcripts

The widest blast radius in the repo: six scripts read these
(`agent-read`, `agent-search`, `work-context`, and the three `session-*.sh`). It is also the surface most
likely to change quietly, because it is a data format rather than a
mechanism.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| C1 | The projects dir encodes a worktree as `-Users-name-…` | every transcript reader | No script can find the right directory for a worktree. |
| C2 | Transcript lines are JSON objects with `.type` | every transcript reader | Rendering and filtering break wholesale. |
| C3 | `user`/`assistant` records nest content under `.message.content` | `agent-read` rendering, usage scripts | Conversations render empty. |

### H — hook and statusline inputs (source anchors)

What Claude hands its hooks and statusline beyond the documented fields. Both
rows observed on 2.1.332 on 2026-11-30; the anchors only show the strings are
still in the bundle.

| ID | Assumption | Relied on by | If it fails |
|---|---|---|---|
| H1 | Hooks run with `CLAUDE_CODE_ENTRYPOINT`: `cli` for an interactive session, `sdk-cli` for `claude -p` | `rex-pane-name --claude-end` | A quitting Claude no longer hands its pane back to the directory name. The registry can't stand in: its record is already gone by SessionEnd. |
| H2 | Statusline input carries `session_name` (null until named) and refreshes after `/rename` | `statusline/plugins.d/9.00-rex-pane` | A `/rename` reaches the Rex pane on the next prompt instead of at once. Nothing else breaks. |

### D — the stamp

| ID | Assumption | If it fails |
|---|---|---|
| D1 | `docs/verified-against` matches the running build | Not a breakage. The assumptions were confirmed against a different build. Re-verify — **including the behavioural checks below** — then bump the file. |

## What is automated, and the one thing that isn't

`bin/claude-send` reimplements discovery, ref derivation and sending in the
shell, so most of the behavioural half is now machine-checkable — `bats
bin/claude-send.bats` stands up real unix sockets and exercises the probe and
the send for real:

- **Roster contents** — `claude-send --list` builds its own roster from the
  registry plus a connect probe. Compare it against a Claude session's
  `ListAgents` output; the names and refs should match row for row.
- **Ref derivation** — computed with `shasum -a 256` and asserted in the suite.
- **Reachability** — asserted directly: a socket file with no listener behind it
  must not appear, and a send to it must fail.
- **Delivery** — a full round trip (write to a socket, confirm the bytes land)
  runs against a real listener in the suite.

**The manual checks are the ones that need Claude in the loop**, because bash
cannot call `SendMessage` and cannot see whether a message was accepted:

- **The addressing rule.** Send to a peer by bare name with no prior pin: a name
  matching exactly one live row should land. Send to a prefix matching two or
  more rows: it should be rejected with an error naming their refs. Send with
  the ref: it should land. A change here means the `consult` skill's addressing
  guidance is wrong.

  Prefer the ambiguous-prefix probe for the rejection half — it is refused
  sender-side and never reaches anyone, so it costs no peer a turn. Every probe
  that *lands* interrupts a working session, so say in the message that it is a
  contract probe and that no reply is needed.

  A `success` tool result proves only that the socket accepted the bytes. If the
  delivery half is what you are checking, confirm from the receiving end. A fake
  peer that never acknowledges gets the bytes and still reports `unconfirmed`.

- **Unauthenticated sends.** `claude-send` sends no auth line, and a receiver that
  drops the message looks the same as one that took it: `--send` exits 0 either
  way (tested 2026-12-25 against a listener that hangs up). From a session, run
  this in the background with that session's own ref, then answer it:

  ```bash
  env -u CLAUDE_CODE_MESSAGING_SOCKET claude-send --ask REF "contract probe, reply pong"
  ```

  It should print the reply. If the question never arrives, this platform now
  requires auth; see [the protocol doc](inter-claude-protocol.md). This also
  covers E4 for real, and costs no peer a turn.

That distinction matters: `claude-send`'s suite proves the *transport and
registry* still work. It cannot prove that Claude's own resolver, pins and message
envelope are unchanged, because it deliberately bypasses all three.

Recorded in [inter-claude-protocol.md](inter-claude-protocol.md) with the exact
commands and their last observed output.

## When something goes red

1. **Don't rewrite the consumer first.** Find out what the mechanism became.
   `bin/claude-src` shows which strings survive nearby; how it behaves now has to
   be tested. See [reading-the-claude-binary.md](reading-the-claude-binary.md).
2. **Update the doc that owns the claim**, not just the test. Each row above
   names one.
3. **Then** fix the consumer, and only then bump `docs/verified-against`.

Bumping the stamp is the last step, and it asserts something specific: that
every assertion but D1 passed *and* the manual checks above were run. Bumping
it to silence the hook without doing the second half is how this whole thing
quietly stops being true.

## Adding an assumption

When you make something in agent-rig depend on a new Claude Code internal, add
a row here and a matching test. The rule of thumb: if a Claude Code release
could break it and you would not find out until a user hit the bug, it belongs
in the contract.
