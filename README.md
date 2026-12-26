# agent-rig

Opinionated customizations for [Claude Code](https://docs.anthropic.com/en/docs/claude-code) — agents, skills, a SuperDB-powered two-line statusline, and an installer to wire it all up.

## What's here

### `agents/`

Custom agent definitions (`.md` files) that get symlinked into `~/.claude/agents/`:

- **bash-reviewer** — bash code review and best practices
- **security-reviewer** — secrets, API security, infrastructure

### `rules/`

User-level rules (`.md` files) symlinked into `~/.claude/rules/`. Loaded at the start of every Claude Code session across all projects.

- **tdd-preference** — prefer test-first when modifying code with an existing test suite; flag when coverage is missing
- **verify-before-closing** — after a merge, check production, clean up the ticket, branch and worktree, and name deferred work

### `bin/`

CLI tools symlinked into `~/.local/bin/`:

- **claude-src** — search the text inside the installed Claude Code binary: prompts, log lines, setting names. `claude-src '[uds-messaging]'`. See [docs/reading-the-claude-binary.md](docs/reading-the-claude-binary.md).
- **wt-new** — `wt-new <branch>` creates a git worktree beside the current one and runs the repo's setup hook. Prints the new path on stdout. See [docs/worktree-setup-hook.md](docs/worktree-setup-hook.md).
- **wt** — fuzzy-select a worktree of the current repo and print its path.
- **pi-sync** — install the [pi](https://github.com/earendil-works/pi) packages listed in `pi/packages.txt` on this machine. `pi-sync --check` reports drift without touching the network.

Both `wt` commands print a path rather than changing directory, because a subprocess cannot `cd` its caller's shell. The `cd` half lives in `shell/rig.zsh`.

### `shell/`

Sourced shell code — not symlinked, because it has to run *in* your shell. Add to `~/.zshrc`:

```sh
source ~/modev/agent-rig/shell/rig.zsh
```

`install.sh` checks for this line and prints the instruction if it's missing; it will not edit `.zshrc` for you. Defines `new_wt` and `wt` as thin `cd "$(...)"` wrappers over the `bin/` commands.

### `skills/`

User-level skills symlinked into `~/.claude/skills/`:

- **/simplify** — simplify changes, especially by removing comments that merely narrate code
- **/rexr** — Rex moves for Claude: spawn, takeover, watch, tidy. Adds to Rex's own `/rex` guide (installed by `rex skill setup`, not this repo), which is why it isn't named `rex`

`/simplify` is linked into `~/.agents/skills/` (discovered by Pi and OpenCode)
and `~/.codex/skills/` (Codex's user skill directory). Claude Code gets the same
skill through its `~/.claude/skills/` link.

**Tip:** Skills support inline shell execution with `` !`command` `` syntax in the markdown body. The command runs at invocation time and its output is injected as context before Claude sees the prompt. The built-in `/commit` skill uses this to pre-load `git status`, `git diff HEAD`, etc. Useful for building skills that need live system state.

### `statusline/`

A three-line statusline for Claude Code, powered by [SuperDB](https://superdb.org) (`super` CLI):

All lines are plugin-driven — assembled from executable scripts in `statusline/plugins.d/`. Filename format is `<line>.<order>-<name>` (e.g. `1.10-project`, `2.90-cost`): the part before the dot selects the line, the part after controls ordering within it.

| Plugin | Segment |
|--------|---------|
| `1.10-project` | project name |
| `1.20-git` | git branch + status |
| `1.30-dir` | relative directory |
| `1.40-version` | Claude Code version |
| `1.50-model` | model + effort-level bars |
| `2.10-context` | context size in k tokens, green → yellow → red between 100k and 200k |
| `2.76-rate-limits-pacman` | 5h / 7d rate-limit usage + reset, as mood face + pac-man bars |
| `2.77-spend` | credit spend + pace against the UTC day — a shim, see below |
| `2.90-cost` | session cost |
| `3.10-hud` | [`hud`](https://github.com/chrismo/hud) status bar (optional, skipped if hud not installed) |

`2.77-spend` renders nothing itself. The segment
(`38% $229/$611 | 24h [···●·◇··] 8h`) is built by
`scripts/claude-daily-spend-statusline.sh` in the claude-plugins marketplace
repo, and the plugin shells out to it. The way to notice that script breaking
is to run it rather than keep a parallel copy here that drifts — so this statusline
renders from the artifact an outside user gets. Point the plugin somewhere
else with `AGENT_RIG_SPEND_STATUSLINE`, or edit the one path at the top of
it. Missing checkout means a missing segment, silently.

Drop any executable into `plugins.d/` to add a segment. The script receives `CLAUDE_STATUS_INPUT` env var pointing to the session JSON. Output a string on stdout; empty output = segment skipped.

Override the plugin directory with `STATUSLINE_PLUGIN_DIR` env var.

Requires `super` 0.6.0, installed with [asdf-superdb](https://github.com/chrismo/asdf-superdb) (see [Install](#install)). The scripts pin their version through asdf, which a Homebrew `super` ignores.

### `hooks/`

**Internals drift** (`internals-drift.sh`) — a `SessionStart` hook that warns when Claude Code has moved past the version agent-rig's internals were last verified against. See [docs/internals-contract.md](docs/internals-contract.md).

`lemma-commit.sh` and `lemma-brief.sh` belong to the lemmalog experiment and are not installed. See [experiments/lemmalog/README.md](experiments/lemmalog/README.md).

### `terminal/`

Terminal configs: `ghostty/` (Ghostty/Moestty config and icon) `rex/init.lua` (Rex keybindings, mirroring the Ghostty split and tab keys; notes in `terminal/REX.md`), and `fresh/` (the fresh editor; notes in `terminal/FRESH.md`). The installer links every file under `terminal/<app>/` into `$XDG_CONFIG_HOME/<app>/` (default `~/.config/`). A real file already at a destination is left alone and reported. `fresh/` is linked as a whole directory instead, because fresh replaces `config.json` when it saves; what it generates there is gitignored, plugins included. These moved here from brain's `xdg/`: Ghostty on 2026-10-30, fresh on 2026-12-23.

### `pi/`

- **`packages.txt`** — the pi packages this rig expects, one `pi install` source per line.
- **`mcp.json`** — shared MCP servers in the tool-agnostic format, symlinked to `~/.config/mcp/mcp.json`.
- **`extensions/personal-footer.ts`** — personal hud and current-branch PR status for pi's footer.

pi records what it has in `~/.pi/agent/settings.json`, in the same record as
machine-local settings (theme, last-seen changelog) and next to its credentials,
so that file can't be owned or symlinked by this repo. `packages.txt` is the
portable half of it, and `pi-sync` applies it:

```bash
pi-sync            # install whatever this machine is missing
pi-sync --check    # report drift only — no installs, no network
```

The flow is one-way, manifest → machine. `pi-sync` never removes anything; a
package installed here but absent from the manifest is *reported*, which is the
cue to add it if it belongs on every machine.

`install.sh` only symlinks `pi-sync` — it never runs it. `pi install` reaches the
network and pi isn't on every machine, and the installer stays a fast offline
settings merge (same split as `bin/lemma-install` and the lemmalog engine).

Four more things cross over into pi, all from `install.sh`:

**Skills.** pi discovers any directory with a `SKILL.md` under `~/.pi/agent/skills/`,
so the harness-agnostic skills here are symlinked there too — `consult`,
`dialogue`, `kaomoji`, `outline`, `simplify`, `work-context`. It's an allowlist, not a glob: most skills
in this repo instruct Claude-only tools (`issue-upkeep` spawns Agents), and
a skill telling pi to use a tool pi doesn't have is worse than no skill at all.

**Agents.** When Pi's agent directory already exists, `install.sh` generates
Pi-compatible copies of `agents/*.md` in `~/.pi/agent/agents/` (or under
`PI_CODING_AGENT_DIR`). Claude tool names become lowercase Pi names; `Glob`
becomes `find` and `WebFetch` becomes `bash` for fetching via shell commands.
The prompt bodies are unchanged. Re-installing refreshes the repo's named agents
and leaves other agents alone. This requires Pi's **subagent extension** (the
installer does not install it), not built-in agent discovery. Invoke one with
“Use the bash-reviewer subagent to review the current diff”; agent files do not
create slash commands.

**Personal footer.** `install.sh` symlinks `pi/extensions/personal-footer.ts` into
`~/.pi/agent/extensions/`. It renders the current branch's PR URL (from
`gh pr view`, not a hardcoded remote) alongside other extension statuses such
as dscout's Ganglia budget, with `hud bar` on the **bottommost** line. Pi has
no widget slot after the footer, so this extension replaces the default footer
and reproduces its directory/branch and basic usage/model lines. Missing
`hud`/`gh` simply omit their entries; PR refreshes at the end of each turn,
hud every 30 seconds. Reload pi after changes.

**MCP servers.** pi has no native MCP — that's a stated design position, not a gap —
so `pi-mcp-adapter` supplies it and reads `~/.config/mcp/mcp.json` as its
lowest-precedence source. `pi/mcp.json` is tracked here and symlinked there, which
makes it a default that `~/.pi/agent/mcp.json`, a project `.mcp.json` and
`.pi/mcp.json` can all override. Only portable servers belong in it: the adapter
interpolates `${VAR}` in args and env values but takes `command` literally, so
anything launched from a per-machine build path (lemmalog) gets registered locally
instead. An existing real file at that path is reported, never overwritten.

Claude Code's own user-scope servers stay in `~/.claude.json` where `claude mcp add`
put them; `pi-mcp-adapter init` imports those into pi separately. A *project*
`.mcp.json` needs neither step — Claude Code and the adapter both read it, so a
repo's servers are declared once.

Both sections are skipped entirely when `~/.pi/agent` doesn't exist. This repo is
deployed to machines that will never run pi, and an installer that invents `~/.pi`
on them is claiming a tool that isn't installed.

### OpenCode

OpenCode already reads Claude-compatible skill paths (`~/.claude/skills/` and
`~/.agents/skills/`, per its [skills docs](https://opencode.ai/docs/skills/)), so
the skills installed for Claude are discovered by OpenCode with no extra wiring.

Agents are different: OpenCode does not read `~/.claude/agents/`. When
`~/.config/opencode` already exists, `install.sh` generates OpenCode-format copies
of `agents/*.md` in `~/.config/opencode/agents/` (or under `OPENCODE_CONFIG_DIR`).
`name:` is dropped (the file name names the agent), `mode: subagent` is added
(OpenCode's default would also put them in the primary Tab-cycling UI), and
Claude's allowlist `tools:` becomes an OpenCode `permission:` map — listed tools
allowed, and the action tools the agent did not list denied, so the review agents
stay read-only instead of inheriting OpenCode's permissive global defaults. Prompt
bodies are unchanged; re-installing refreshes the repo's named agents and leaves
other agents alone.

This section is skipped when `~/.config/opencode` doesn't exist, for the same
reason the pi install is gated.

### `docs/`

- **`reading-the-claude-binary.md`** — what `claude-src` can and can't tell you from the shipped binary, and what it has settled so far

## Install

Prerequisites: [SuperDB](https://superdb.org) for the statusline.

```bash
# Install super
asdf plugin add superdb https://github.com/chrismo/asdf-superdb.git
asdf install superdb 0.6.0
asdf set --home superdb 0.6.0

# Clone and run the installer
git clone https://github.com/chrismo/agent-rig.git
cd agent-rig
./install.sh
```

The installer:
1. Configures `~/.claude/settings.json` with the statusline command
2. Installs Claude hooks that report session state to Rex's Activity filter (`bin/rex-status`; a no-op outside Rex), and label each agent's Rex pane after the session or its directory (`bin/rex-pane-name`), and warn when Claude Code has moved past the verified version
3. Merges `permissions/{allow,deny}.sup` into `~/.claude/settings.json`
4. Merges `sandbox/allow-write.sup` into the sandbox allowWrite list
5. Symlinks skills into `~/.claude/skills/`
6. Symlinks agents into `~/.claude/agents/`
7. Symlinks rules into `~/.claude/rules/`

## Dependencies

- **[SuperDB](https://superdb.org)** (`super`) — powers the statusline's data extraction and formatting
- **[hud](https://github.com/chrismo/hud)** (optional) — external status bar displayed on statusline line 2
