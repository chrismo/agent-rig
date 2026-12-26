# fresh editor

Terminal text editor: https://getfresh.dev/ — installed via homebrew, **0.5.1** when
most of this was written, 0.5.13 as of 2026-12-23. Config: `terminal/fresh/`. Moved here
from brain's `tools/fresh.md` on 2026-12-23.

Evaluating as a possible replacement for micro.

Background reasoning from the evaluation session is in the `home` repo at
`tech/notes/terminal-editors.md` (commit 2c9a3f4).

## Learn TODO

_Items I still reach to JetBrains for because I don't have these tasks fast
enough in my head and fingers:_

GENERAL       | Ctrl+N for new file, Ctrl+V to paste. 
OPEN ANY FILE | Ctrl+'

### find a word, then select ALL instances at once for fast find/replace.

... there are add_cursor_next_match actions, unbound, that's it for now ...

### multi-select cursors on a several/all lines of text I paste in.

Ctrl+Alt+up/down (Caps/A/D)+up/down

Shift+Alt+I — cursor at every **selected** line's end.

Ctrl+Shift+A to select all.

### sort lines

Ctrl+P - Sort

## Cheat sheet

The keys actually worth remembering. "src" is `base` (ships with the `macos`
preset) or `mine` (this repo's `config.json`).

| Key               | Does                       | src  |
|-------------------|----------------------------|------|
| `Alt+W`           | **close file/tab**         | base |
| `Ctrl+D`          | delete line                | mine |
| `Ctrl+Shift+D`    | duplicate line             | mine |
| `Ctrl+W`          | delete word left           | mine |
| `Ctrl+A` `Ctrl+E` | line start / end           | base |
| `Home` `End`      | line start / end           | base |
| `Alt+←` `Alt+→`   | word left / right          | base |
| `Alt+↑` `Alt+↓`   | move line up / down        | base |
| `Ctrl+P`          | quick command              | base |
| `Ctrl+Shift+P`    | **command palette**        | mine |
| `Ctrl+T`          | go to symbol (palette `@`) | base |
| `Ctrl+O`          | open file (`path:line`)    | base |
| `Ctrl+'`          | **open any file**          | mine | 0.5.1 override — see collisions |
| `Ctrl+;`          | open file tabs, no buf-only| mine | 0.5.1 override — see collisions |
| `Alt+/`           | live grep                  | base |
| `Ctrl+Shift+R`    | goto file                  | mine |
| `Ctrl+Shift+E`    | recent buffers             | mine |
| `F12`             | go to definition           | base |
| `F3`              | **follow file name** in `.txt` `.md` `.adoc`, else go to definition | mine |
| `Shift+F3`        | back to where you last followed from | mine |
| `Cmd+[` `Cmd+]`   | navigate back / forward    | mine |
| `Shift+F12`       | find references            | base |
| `F8`              | next diagnostic            | base |
| `Ctrl+S`          | save **all**               | mine |
| `Alt+T`           | integrated terminal        | mine |
| `Alt+]`           | next split                 | base |
| `Ctrl+Shift+M`    | maximize split             | mine |
| `Ctrl+Alt+L`      | format buffer              | mine |
| `Alt+1`           | toggle file explorer       | mine |
| `Alt+9`           | **toggle git changes dock** | mine |
| `Ctrl+Alt+←` `→`  | prev / next buffer         | mine |
| `Ctrl+-`          | toggle fold                | mine |
| `Ctrl+Shift+Alt+W`| **rewrap paragraph**       | mine |
| `Alt+Shift+bar`   | shell cmd on selection     | base |
| `Ctrl+Q`          | **QUIT the editor**        | base |

Palette-only, built into fresh (no key yet):

- **`Git`** — blame, log, log-current-file
- **`Package`** — install/sync plugins (`Package: Sync Registry` first)
- **`init: Reload init.ts`** — reload `init.ts` (none here now)
- **`Package: Update`** — re-fetch an installed plugin from its recorded source
- **Keybinding Editor** — bind things interactively

**Written here — not a fresh feature**:

- **Follow File**, **Follow Back** — the follow-file plugin, in
  [chrismo/fresh-plugins](https://github.com/chrismo/fresh-plugins). On `F3` and
  `Shift+F3`, so those keys do nothing on a machine without it.
- **Git Changes: Toggle Dock** — the git-changes plugin, in the same repo. A
  pane on the right listing only the changed files, grouped as conflicts /
  staged / unstaged / untracked. On `Alt+9`.
- **Rewrap Paragraph** — the reflow plugin, in the same repo. Hard-wraps the
  paragraph under the cursor. Nothing in the registry replaces it.
  Bound to `Ctrl+Shift+Alt+W`; also in the palette.

Recovery: **`fresh --safe`** skips `init.ts` and all plugins.

Gotchas that cost time: `Ctrl+←/→` are eaten by **macOS** Mission Control;
`Cmd+W` is eaten by **Ghostty**; single-buffer `save` currently has **no key**
(`Ctrl+S` was taken for save-all).

## Where the facts came from

The docs are thin and the config schema isn't published, but **the binary
carries both the keymaps and the action table as embedded JSON**. That's the
authoritative source, and it settles most of what the docs leave open:

```sh
B=$(readlink -f "$(which fresh)")   # do not hardcode the version path
strings -n 3 "$B" | grep -B8 -A8 '"action": "delete_line"'   # keymap entries
strings -n 3 "$B" | grep -o 'action\.[a-z0-9_]*' | sort -u   # 524 action ids
```

Also useful, and works from a bare shell (no session needed):

```sh
fresh --cmd config show                  # effective config, as JSON
fresh --cmd config paths                 # config/data/log dirs
fresh --config <path> --cmd config show  # validate a config without installing it
```

`fresh --cmd command list` does *not* work from a bare shell — it needs
`$FRESH_SESSION`, so run it from fresh's integrated terminal. But the `strings`
route above gets the same action ids without a session.

## Wishlist

"Confirmed" = found in the binary's keymap/action table — that is *existence*,
not proof it behaves as expected. Only two rows have been exercised for real:
hard rewrap (used daily) and git (the data dir fills with `.diff` files). The
rest is read, not run.

| Want                      | Status | Evidence  | Notes                                         |
|---------------------------|--------|-----------|-----------------------------------------------|
| auto-save                 | done   | confirmed | `auto_save_enabled: true`, 2s — already on    |
| duplicate line            | yes    | confirmed | `duplicate_line`; unbound by default          |
| delete line               | yes    | confirmed | `delete_line`; `ctrl+alt+k` in macos map      |
| find file                 | yes    | confirmed | `Ctrl+O` = `open`; `Ctrl+P` = `quick_open`    |
| multiple cursors          | partial| confirmed | `Ctrl+D`, `Ctrl+Alt+Up/Down`, `Esc` clears    |
| go to definition          | yes    | confirmed | `F12`; `Shift+F12` refs, `Ctrl+F12` impl      |
| call hierarchy            | **no** | confirmed | No such action among the 524                  |
| git diff, current changes | yes    | confirmed | Palette commands (`cmd.git_*`), not actions   |
| git diff from log         | yes    | confirmed | `Git Log`, `Git Log: Current File`            |
| hard rewrap paragraph     | yes    | **works** | Own plugin, installed; `Ctrl+Shift+Alt+W`     |
| auto-size panes           | **no** | confirmed | Manual resize only — see below                |
| close a file              | yes    | **works** | `Alt+W` — a base default, just undiscoverable |
| command palette           | yes    | **works** | Existed but **unbound**; now `Ctrl+Shift+P`   |
| reload config w/o restart | **no** | confirmed | Disk edits need a daemon restart; Settings UI applies live |
| explorer follows editor   | done   | confirmed | `file_explorer.follow_active_buffer` — now on |

**Git: I was wrong to doubt it.** An earlier version of this note marked the git
features "docs only" because there are no git *actions* among the 524 and the
strings `Review Diff` / `Git Log` don't appear in the binary.

Both observations were true and the conclusion was still wrong. **Git is
implemented as palette commands, not actions** — `cmd.git_blame`, `cmd.git_log`,
`cmd.git_log_current_file`, `cmd.git_blame_go_back`, `cmd.git_blame_close`. The
action table was simply the wrong place to look, and searching for the docs'
display names instead of the command keys missed them.

**Explorer follows the editor** (JetBrains "Autoscroll from Source") is a config
flag, not an action: `file_explorer.follow_active_buffer`, default `false`, now
`true` in the tracked config. The action table has no `reveal`/`sync` entry, so
searching there finds nothing — the giveaway is the internal log line
`sync_file_explorer_to_active_file: taking file_explorer for async expand`.
Same lesson as git below: not everything lives in the 524 actions.

Confirmed live: `~/Library/Application Support/fresh/git-show/` is full of
`.diff` files written during this session. The feature is running.

Search the palette for **`Git`**. Also note the bundled plugins are Git Grep,
Git Find File, TODO Highlighter and Diff Chunk Navigation — the "GIT find files"
hit earlier was Git Find File, which is why `Ctrl+O` felt like a different
thing.

**Lesson worth keeping:** absence from the action table is not absence from the
editor. Palette commands, bundled plugins and actions are three separate
namespaces, and only the third is in that list of 524.

## The plugin ecosystem

| Repo                                                | What                         |
|-----------------------------------------------------|------------------------------|
| `github.com/sinelaw/fresh`                          | fresh itself                 |
| `github.com/sinelaw/fresh-plugins-registry`         | official registry, 6 entries |
| `github.com/sinelaw/fresh-plugins`                  | first-party monorepo, **9**  |
| `github.com/2fd/dotfiles-fresh-language`            | `.env` syntax                |
| `github.com/PavelLoparev/fresh-text-actions-plugin` | encode/decode/transform      |

**The monorepo has more than the registry lists.** Registered: calculator,
color-highlighter, todo-highlighter, amp. *Un*registered, so
`Package: Install Plugin` never shows them: **csv, emmet, languages,
spellcheck, themes**. `spellcheck` looks worth a try for prose.

Install an unregistered one with `Package: Install from URL` and a `#subdir`
fragment — top-level, no `packages/` prefix (the registry entries confirm the
form):

```
https://github.com/sinelaw/fresh-plugins#spellcheck
```

Extra registries go in `packages.sources` (an array; the default is already
there), then `Package: Sync Registry`.

**Nothing anywhere does reflow or pane layout** — not the registry, not the
monorepo, not either third-party repo. So the rewrap plugin here stays ours,
and auto-sizing panes is a real gap rather than a discovery failure.

### Maturity vs micro, with numbers

|                    | fresh                   | micro         |
|--------------------|-------------------------|---------------------------|
| Official listing   | 6 entries               | **37 entries**            |
| Third-party        | 2                       | most of them              |
| Authors            | ~one (`sinelaw`)        | many                      |
| Plugin language    | TypeScript              | Lua                       |

micro's 37 (from `micro-editor/plugin-channel`) includes colorschemes, so it
isn't 37 plugins — but it's still multiples of fresh's 6, and the spread of
*authors* is the sharper difference. fresh is young and largely one-maintainer.

Two things that cut the other way, and shouldn't be flattened out:

- **fresh's plugins are TypeScript against a typed API**; micro's are Lua. For
  the one plugin actually needed here, that mattered.
- **Neither has a reflow plugin.** `micro.md` records none as of Jan 2025, and
  fresh's registry and monorepo have none either. So on the gap that would
  actually be felt, the ecosystems are tied at zero — and this config now has
  one.

## Hard word wrapping

Fresh has no native reflow — `line_wrap` is soft only. **But it has micro's
escape hatch, already bound:**

```
action.shell_command_replace   "Run shell command and replace"
                               "pipe buffer/selection through shell command and replace"
default binding: alt+shift+|
```

So: select a paragraph, `Alt+Shift+|`, `fmt -w 80` — the same move as micro's
`> replace "fmt -w 80"`, with no plugin needed.

**Tried it — the round trip is bad in practice.** It prompts for the shell
command every time and needs the paragraph hand-selected first, so a one-key
reflow becomes select-then-type-`fmt -w 80`. Technically capable, not usable.

### The plugin

So `init.ts` registers **Rewrap Paragraph** — finds the blank-line-delimited
paragraph under the cursor, reflows it, no selection and no prompt. Bound to
`Ctrl+Shift+Alt+W` — see the keybinding note below.

**Source: [chrismo/fresh-plugins](https://github.com/chrismo/fresh-plugins),
installed as a package** — no longer in this repo.

```
Package: Install from URL
https://github.com/chrismo/fresh-plugins#rewrap
```

Everything before `#` is the clone URL; everything after is a repo-relative
path. It lands in `~/.config/fresh/plugins/packages/rewrap/` with a
`.fresh-source.json` recording the origin, so `Package: Update` can re-fetch.

`init.ts` used to hold this and is now deleted — it contained nothing else.
**Both at once is an error, not a warning**: the second registration fails with
`Command 'Rewrap Paragraph' already registered by plugin 'init.ts'`, the plugin
fails to load, and it surfaces as an unhandled promise rejection.

Two details that matter:

- **Offsets are UTF-8 bytes, JS strings are UTF-16.** Line offsets are built
  with `editor.utf8ByteLength()`, not `.length`. Getting this wrong corrupts any
  paragraph containing an em-dash — which is most of these notes.
- **An unhandled promise rejection kills the whole plugin runtime**, per the
  plugin docs, so the handler body is entirely inside one `try/catch`.

The reflow itself preserves leading indent and hang-indents under list markers
(`-`, `*`, `+`, `1.`, `>`); tested against plain, bullet, em-dash, already-
wrapped and indented paragraphs.

#### Runtime results (2026-08-08)

**The plugin works.** Run from the palette (`Ctrl+Shift+P` → "Rewrap Paragraph")
it reflows correctly, from the cursor alone, no selection needed.

**Binding a plugin command.** The first attempt used
`{"action": "plugin_action", "args": {"name": "Rewrap Paragraph"}}`, guessed
from the i18n string `"Plugin Action: %{name}"`. Wrong on both counts.

`keybindings.rs` `from_str` (~917) ends with:

```rust
_ => Self::PluginAction(s.to_string()),
```

**Any unrecognized action string becomes a plugin action**, and per
`api.rs:4630` that dispatches the **handler** name — the `registerHandler`
global — not the command label. So the binding is simply:

```json
{"key": "w", "modifiers": ["ctrl","alt","shift"],
 "action": "rewrap_paragraph", "when": "normal"}
```

There is no `plugin_action` indirection and no `args`. Same for any future
plugin: bind the handler name directly.

Diagnostic before assuming the shape is wrong: press **`Alt+/`** (a shipped
default, `open_live_grep`). If live grep opens, Alt reaches fresh and the
binding shape is at fault. If not, every `alt` binding here is suspect.
(Ghostty has `macos-option-as-alt = true`, so Alt *should* arrive.)

**Undo takes two steps**, and the first one looks alarming: the paragraph
vanishes entirely, then the second undo restores the original. That's because
the edit is `deleteRange` + `insertText` — two operations, two undo entries.

No fix found. There is **no undo-grouping or transaction API** in `fresh.d.ts`:
no `beginEdit`/`endEdit`, no replace-range call, and `executeActions` sequences
built-in *actions* rather than wrapping arbitrary edits in one undo. So this may
be inherent to the plugin API — a reasonable upstream question (seen on 0.4.7).

#### Loading it: restart, or the palette

**Simplest: quit fresh and relaunch.** `init.ts` is loaded as a plugin at
startup, and `config.json` keybindings are read at startup too, so one restart
picks up both.

**Bare `fresh` attaches to a daemon, and closing the window leaves it running**
with the config it started with, so a new window still has the old keys. Save,
then restart the daemon (this closes every window attached to it):

```
fresh --cmd daemon kill orchestrator
```

`fresh FILE` runs without the daemon.

To iterate *without* restarting, use the palette — these are real commands:

```
init: Reload init.ts        re-read + run; drops the previous copy's commands
init: Check init.ts         syntax only
init: Edit init.ts          opens it
```

The `fresh --cmd init reload` / `command run` forms do the same thing but need
`$FRESH_SESSION`, which only exists inside fresh's **integrated terminal**
(`Alt+T` here, via `open_terminal`). From an outside shell they just error. Only
`init check`, `config show` and `config paths` work from a bare shell.

Note `init check` reports `ok` when the file **doesn't exist**, so "ok" alone
isn't proof it checked anything. It does report real syntax errors with
line:col — verified by feeding it a broken file.

#### Reaching the palette at all

The **unfiltered `command_palette` is unbound in every preset** — `Ctrl+T` is
the `filter: "@"` (go to symbol) variant, and `Ctrl+P` is `quick_open`. So out
of the box there is no way to browse commands by name. The config now binds:

```json
{"key": "p", "modifiers": ["ctrl","shift"], "action": "command_palette",
 "args": {}, "when": "global"}
```

`Ctrl+Shift+P` — free in every preset, matches VS Code, and `global` so it
toggles closed on a second press the way `Ctrl+P` does.

**Checked the registry — nothing to adopt.** The configured source is
`https://github.com/sinelaw/fresh-plugins-registry`, and it holds **six**
plugins: calculator, color-highlighter, todo-highlighter, amp, dotfiles,
text-actions. Nothing for reflow, git, or panes. So the hand-rolled one stays.

The package manager is reached by searching the palette for **`Package`** — the
docs say `pkg: Install Plugin`, but the real command is **`Package: Install
Plugin`**. Others: `Package: Sync Registry` (needed first, the local list starts
empty), `Install Theme`, `Install from URL`, `Show Outdated`, `Update All`,
`Remove`, `Packages`.

(An earlier version of this note claimed fresh lacked this and was worse than
micro here. Wrong — the action exists and ships bound.)

## Multiple cursors

`Ctrl+D` next occurrence, `Ctrl+Alt+↑/↓` above/below, `Esc` clears.
`Alt+Shift+arrows` block select. Also `add_cursors_to_line_ends`.

**No mouse gesture.** No `add_cursor_at_mouse`-style action exists among the 524
— consistent with the docs, which list only double-click+drag (extends selection
word-wise). So JetBrains Opt+click / Opt+drag don't port.

Worth noting the micro config *does* bind keyboard multi-cursor (`Alt-n`
spawn, `Alt-p` remove, `Alt-m` skip, `Alt-Up/Down`), so the keyboard pattern
isn't foreign — it's the JetBrains habit specifically that's mouse-based.

A plugin could add it; `fresh.d.ts:53` gives `mouse_click` with `button`,
`modifiers`, and resolved `buffer_row`/`buffer_col`.

## Splits and panes

**No automatic sizing.** Nothing among the 524 actions balances, equalizes, or
auto-fits splits — no `balance_splits`, no `equalize`, no auto-size setting in
the config either. What exists is all manual:

```
split_horizontal  split_vertical  close_split
increase_split_size  decrease_split_size  toggle_maximize_split
next_split  prev_split  next_pane  prev_pane
```

So the reach is one-step-at-a-time resize plus a maximize toggle. If the want is
"lay three panes out evenly without fiddling", that's a gap — and a plausible
plugin, since `increase_split_size`/`decrease_split_size` are scriptable.

**Almost none of it is bound.** Only `next_split` (`Alt+]`) has a default
binding; `split_horizontal`, `split_vertical`, `increase_split_size`,
`decrease_split_size` and `toggle_maximize_split` are all **unbound** out of the
box, so splits are palette-driven until bound. The config already claims
`Ctrl+Shift+M` for `toggle_maximize_split` (Eclipse `MaximizeToolWindow`);
the rest are free real estate if splits become a daily thing.

## Closing things

`Ctrl+W` is delete-word here (Eclipse + micro), and `Cmd+W` never arrives —
Ghostty takes it and closes its own tab. So the obvious two are both spoken for.

| Key       | Does                | Source                               |
|-----------|---------------------|--------------------------------------|
| `Alt+W`   | `close_tab`         | **`macos` base default** — use this  |
| `Ctrl+F4` | `close_tab`         | This config (Eclipse `CloseContent`) |
| `Ctrl+Q`  | **`quit`**          | Base default — quits the *editor*    |

`Alt+W` needed no configuration at all; it was there the whole time. Worth
remembering as a pattern — before adding a binding, check what the 279-binding
base already does, because it is far denser than the docs suggest.

**Watch `Ctrl+Q`.** It's `quit`, not close-tab. Don't let it become a reflex.

`close_split` is **unbound** — see the splits section; it's part of the same
open real estate.

## Keymap

### The presets, with real numbers

Extracted from the binary and resolved through their `inherits` chains, keying
on `(modifiers, key, when)` so later maps override earlier ones. "Own" is what
the map declares; "effective" is after inheritance.

| Preset      | Own | Inherits | Effective | `normal` ctx | Notes                                      |
|-------------|-----|----------|-----------|--------------|--------------------------------------------|
| `default`   | 265 | —        | 265       | 137          | `ctrl+x` cut, `ctrl+t` palette             |
| `macos`     | 58  | default  | **279**   | 147          | Terminal-safe Mac adaptations. **Current** |
| `vscode`    | 4   | default  | 266       | 138          | Only 4 bindings of its own                 |
| `emacs`     | 106 | —        | **98**    | 53           | Standalone — does *not* inherit default    |
| `macos-gui` | 52  | macos    | 330       | 189          | Cmd/Super — useless in a terminal          |

(`emacs` declares 106 but resolves to 98: eight entries collide on the same
key+context within the map itself.)

These counts come from resolving inheritance in a script, not from anything
fresh reports directly — the method is above so it can be rechecked.

### Stay on `macos`

An earlier recommendation here was to base on `emacs`. **That was wrong**, and
the numbers are why:

- **`emacs` doesn't inherit.** It's a standalone 98-binding map, so choosing it
  drops ~180 bindings — the whole `default` surface. Not a flavour change, an
  amputation.
- **`emacs` binds `Ctrl+W` to `cut`.** `Ctrl+W` is delete-word-left in *both*
  the Eclipse keymap and `micro/bindings.json` — the one binding already unified
  across both. The emacs base breaks exactly the thing it was recommended for.
- **`emacs` has no `shell_command_replace` binding**, so it loses the rewrap
  hatch above.
- **`vscode` is nearly nothing** — 4 bindings of its own, and it inherits
  `default`, not `macos`, so on a Mac terminal it *loses* the Ctrl+Shift
  adaptations.

`macos` is the richest base and the one built for this exact environment. Keep
it and layer overrides.

### Cmd is the real constraint

The JetBrains keymap is `Eclipse copy.xml`, `parent="Eclipse"`, **157
overrides** (deviations from stock Eclipse, not a full map). Newest copy:

```
~/Library/Application Support/JetBrains/RustRover2026.1/keymaps/Eclipse copy.xml
```

103 of the 157 use `meta` (Cmd) somewhere. macOS and the terminal consume Cmd
before any TUI sees it. (In Rex that's only true of keys Rex or macOS binds:
`rex.unbind` in `terminal/rex/init.lua` releases a key, and `rex send-key` showed
Cmd+[ and Cmd+] reaching fresh, 2026-12-23.) **But 80 of
the 157 have at least one non-Cmd alternative stroke**, so the portable subset
is larger than "about half".

Good news from resolving the base: **`Ctrl+Shift+D` and `Ctrl+Shift+R` are
unbound in every preset**, so duplicate-line and goto-file keep their native
Eclipse strokes with no collision. Ghostty's KKP support makes `Ctrl+Shift`
reachable.

### The schema (confirmed)

Embedded in the binary, and **validated** — `fresh --config <file> --cmd config
show` accepted all 22 bindings and echoed them back:

```json
{
  "comment": "Cmd+Shift+K -> Delete line (VS Code / macOS standard)",
  "key": "k",
  "modifiers": ["super", "shift"],
  "action": "delete_line",
  "args": {},
  "when": "normal"
}
```

`when` contexts seen: `normal`, `global`, `prompt`, `searchPrompt`, `popup`,
`completion`, `settings`, `menu`, `terminal`, `file_explorer`, `fileExplorer`,
`compositeBuffer`, `dock`. Editor bindings want `normal`.

**Key names are capitalized, and punctuation is literal.** This bit me — the
first draft used `"up"`, `"left"`, `"f4"`, `"minus"`, all of which are wrong:

```
Up Down Left Right Home End PageUp PageDown
Enter Tab BackTab Escape Backspace Delete
F1..F12
letters/digits lowercase: a-z 0-9
punctuation literal: - = . , / ; ' [ ] \ ` |
```

**`--cmd config show` does NOT validate key names.** It accepted every one of
those bad names and echoed them back unchanged. Passing that check proves the
*shape* parses, nothing more. Validate key names against the vocabulary above.

### The base already matches more than expected

Of 30 candidate Eclipse bindings, **10 were already correct** in the `macos`
base — `alt+Up/Down` line move, `alt+Left` word nav, `shift+Home/End` select to
line bounds, `ctrl+Home/End` and `ctrl+shift+Home/End` document bounds. Those
are dropped from the config rather than restated. Two more (`ctrl+Left`
/`ctrl+Right`) went once macOS turned out to eat them, and two more
(`alt+Right`, `alt+shift+Right`) once they proved to be bad overrides of the
base's word-nav pair. Net: 18.

Worth knowing when reading the config: it is a *diff against `macos`*, not the
whole keymap.

### The line ops

Decided 2026-08-08 — these two are the anchor of the whole map:

| Key            | Action           | Eclipse source            | Cost                        |
|----------------|------------------|---------------------------|-----------------------------|
| `Ctrl+D`       | `delete_line`    | `EditorDeleteLine`        | Displaces `add_cursor_next` |
| `Ctrl+Shift+D` | `duplicate_line` | `EditorDuplicate`         | None — slot was free        |

`Ctrl+Shift+D` costs nothing: unbound in every preset, and it's the native
Eclipse stroke, so muscle memory transfers untouched.

`Ctrl+D` is the one real trade. Add-cursor-at-next-match moves to
`Ctrl+Alt+Up/Down` only, which covers vertical column edits but not
select-a-token-and-hit-it-N-times. Judged acceptable because the multi-cursor
habit here is the JetBrains **mouse** gesture, which fresh has no equivalent for
either way — so nothing that was actually in use gets lost.

### macOS eats `Ctrl+←` and `Ctrl+→`

Observed 2026-08-08: bindings on `ctrl+Left` / `ctrl+Right` do nothing. Not a
config bug and not Ghostty — **macOS takes them system-wide** for Mission
Control. `defaults read com.apple.symbolichotkeys` shows hotkeys 79–82 enabled,
keycodes 123/124 (Left/Right) with the control modifier:

```
79  Ctrl+Left        Move left a space
81  Ctrl+Right       Move right a space
80/82  + shift       …and take the window along
```

They fail *silently* when there's only one Space — no space switch to see, and
the keystroke never reaches the terminal. So there's a **third layer** above
Ghostty and fresh, and it wins.

Turned out not to matter: line start/end are already covered three ways, so the
`ctrl+Left/Right` bindings were removed as both unreachable and redundant.

| Key      | Action            | Matches                    |
|----------|-------------------|----------------------------|
| `Home`   | `smart_home`      | Eclipse `EditorLineStart`  |
| `End`    | `move_line_end`   | Eclipse `EditorLineEnd`    |
| `Ctrl+A` | `move_line_start` | micro `StartOfLine`        |
| `Ctrl+E` | `move_line_end`   | micro `EndOfLine`          |

Also `Cmd+←/→` works, via Ghostty translating it to Home/End — the terminal
does the conversion, fresh never sees Cmd. The "Cmd can't reach a TUI" rule
still holds; it just doesn't mean the *gesture* is unavailable.

### Option+Right never arrives as `alt+Right` — and fresh's own fix is dead

The long one. `alt+Left` moved a word left; `alt+Right` opened the **File
menu**. Two wrong theories died before the right answer, and fresh's own
**Help → Debug Keyboard Events** settled it in one keystroke:

```
Raw: Alt+'f'
code=Char('f'), modifiers=KeyModifiers(ALT)
```

**Option+Right arrives as `alt+f`.** macOS terminals have sent `ESC b` / `ESC f`
for Option+Left/Right since forever — that's readline word-motion, and it's why
Option+arrows jump words in your shell. Ghostty matches Terminal.app and iTerm2
here; it is not a bug.

`alt+b` maps to `move_word_left`, so the left arrow worked by accident of
naming. `alt+f` is where it falls apart.

**The bug: `alt+f` is double-bound in fresh's shipped keymap.**

```
alt+f @ global -> menu_open {"name": "File"}   [default]
alt+f @ normal -> move_word_right              [default and macos]
```

Fresh clearly *intended* `alt+f` to move a word right — the binding appears in
both maps, which is exactly the right accommodation for `ESC f`. Its own global
menu binding then makes that unreachable.

Two things were established by testing, not inference:

1. **`global` beats `normal`** — in a buffer, `alt+f` opened the menu.
2. **`global` *consumes* the key rather than deferring.** Rebinding `alt+f @
   global` to `noop` removed the menu and left the key doing **nothing** — the
   `normal` binding still never fired.

On 0.4.7, `move_word_right` on `alt+f` **could not fire under any
configuration**. **Fixed in 0.4.9** — the resolver now reaches `@normal`.
Filed as [#2941](https://github.com/sinelaw/fresh/issues/2941) before the fix
landed.

**But the key still needed the workaround here on 0.4.9**, tested with the
binding absent. The lead is that a plugin **Mode** context (vi) never inherits
`Normal` — `parent_context()` only maps SearchPrompt→Prompt — so every
`@normal` binding is unreachable in a mode and `Global` is the only tier left.
That also explains why nothing but a custom-global binding ever worked.

**Confirmed in fresh's source** (`~/modev/fresh-editor`, `sinelaw/fresh` at
HEAD — so this is not a 0.4.7-only artifact):

`crates/fresh-editor/keymaps/default.json` binds `alt+f` at `global`
(`menu_open{File}`), `normal` (`move_word_right`) and `prompt`.
`macos.json` repeats the normal one with the intent spelled out:

```json
{"comment": "Alt+F -> Word right (standard Emacs/readline)", ...}
```

`crates/fresh-editor/src/input/keybindings.rs` (~2084) resolves in this order:

```
custom global → custom context → custom parent → default global → default context
```

`default global` is checked **before** `default context` — the structural cause.
It also explains why the workaround must be *custom* global: that tier is
checked first of all.

**They already fixed the sibling bug.** The comment above that block cites
**issue #2720**: a user's `alt+h → command_palette` was shadowed by the
default-global Help mnemonic, and the fix moved every custom source ahead of
every default source. That repaired *user overrides* being shadowed; it left
the shipped keymap shadowing *itself*, which is this.

**The collision sweep** (run by the `fresh-editor` session against both shipped
maps — every chord bound at `global` *and* at another context):

| Chord   | global          | shadowed binding                               |
|---------|-----------------|------------------------------------------------|
| `alt+f` | `menu_open`File | `move_word_right` @normal, `prompt_…` @prompt  |
| `alt+e` | `menu_open`Edit | `file_browser_toggle_detect_encoding` @prompt  |
| `alt+g` | `menu_open`Go   | `live_grep_toggle_regex` @prompt               |
| `alt+h` | `menu_open`Help | `live_grep_toggle_ignored` @prompt             |

`alt+v`, `alt+s`, `alt+x` are menu mnemonics with no collision. **`alt+b` has
no global entry at all** — which is precisely why Option+Left works and
Option+Right doesn't, and is the single most persuasive line for a report.

`alt+f` is the worst case (shadows two, one of them the readline motion); the
other three silently break prompt toggles.

macOS can't fix this from JSON: `macos.json` inherits `default`, and
`config.rs:4142` merges child over parent *within the same default tier*, so
`macos.json`'s `alt+f @normal` still loses to `default.json`'s `alt+f @global`.

**Related upstream issues**: #2720 (closed, the custom-vs-default prior art);
**#1916** (open — the `vscode` map binds `alt+Left/Right` to
navigate-back/forward instead of word motion, i.e. the maintainer already
acknowledging macOS Option word-motion is broken); #875 (open — the `Alt+F`
File mnemonic wants i18n, so deleting it isn't free).

**Filed upstream as [#2941](https://github.com/sinelaw/fresh/issues/2941)** —
a trimmed version (summary + the `resolve()` probe order). The full write-up
with repro, collision tables and the silent-failure modes exists in the
`fresh-editor` session and can go in as a follow-up comment.

### Two more collisions that bite *this* config

A sweep across all five keymaps with inheritance resolved: `default` and
`vscode` have 5 collisions each, `emacs` has **0**, and `macos` / `macos-gui`
have **7** — the five menu mnemonics plus two of their own:

```
ctrl+'  @normal jump_to_next_error      [macos]  "Ctrl+' -> Next error (replaces F8)"
ctrl+'  @global quick_open_files        [default]   ← wins in MODE contexts only (0.5.1)
ctrl+;  @normal jump_to_previous_error  [macos]  "Ctrl+; -> Previous error"
ctrl+;  @global quick_open_buffers      [default]   ← wins in MODE contexts only (0.5.1)
```

**Updated for 0.5.1 — the resolution order changed and this table flipped.**
The sweep above was done on 0.4.7, when `global` beat `context` and
`quick_open_files`/`quick_open_buffers` won. [#2941] was fixed in 0.4.9
(within the built-ins, a narrower context beats a broader one), so on 0.5.1
the macos `@normal` bindings **win in normal buffers** and the default's
global file/buffer pickers are shadowed there. They only resolve in a Mode
context, because a mode's key chain is `[Mode, Global]` — no `Normal`.

That produced exactly the confusing bug this config hit: **`Ctrl+'` opened the
file picker only when the active buffer was markdown** (the bundled
`markdown_source` plugin auto-activates a `markdown-source` mode for `.md`
files), and silently resolved to `jump_to_next_error` in every other buffer —
"works in the notes repo, does nothing in other dirs". It's not pwd-dependent
at all; it's file-type/mode-dependent. Verified empirically with a pty driver
(0.5.1, `ESC[39;5u` = kitty `Ctrl+'`): `.txt` buffer → status message
"No diagnostics in current buffer"; `.md` buffer → file picker.

Fixing it costs a `@normal` override, which the config now carries — the
custom tier is probed first, so it beats both built-ins everywhere:
`Ctrl+' → quick_open_files`, `Ctrl+; → quick_open_buffers`. `F8` / `Shift+F8`
still do error navigation, unchanged. The Mac-friendly aliases the `macos` map
deliberately added are lost again, but the file pickers matter more and
`Ctrl+Shift+R`/`Ctrl+Shift+E` covered them anyway.

### The workaround is itself damaged by the bug

The `alt+f` fix has to sit at custom-*global* to beat default-global — and
custom-global outranks custom-*context* by the same inversion. So it also
shadows `prompt_move_word_right`. There is no scoping that avoids this: the
documented workaround for the bug is degraded by the bug.

### "Write your own keymap" is not a remedy either

`keybindings.rs:1650` — `config.resolve_keymap()` loads into
`default_bindings`, while the `config.keybindings` array loads into
`bindings`. So a user-authored keymap lands in the **default** tier; only the
`keybindings` array escapes, because #2720 lifted that whole tier.

But be precise about what a keymap *can* do. `resolve_keymap_recursive`
(`config.rs:4116`) appends the child's bindings after the parent's — *"they
override parent bindings"* — and loading inserts keyed by `(context, key,
mods)`, so a later entry overwrites an earlier one. `global` is just another
context. **A keymap can therefore displace an inherited global binding**, by
rebinding that chord at `global` itself.

What it cannot do is **remove** an entry so a narrower tier gets consulted. It
can only replace the action, and `noop` replaces it with `Action::None`, which
wins and kills the key. So the entry stays in the global tier no matter what
you put in it, and fall-through can never be restored.

That's why `macos.json` genuinely cannot retire `F8` — and precisely why `F8`
still works.

**No unbind mechanism exists.** `noop`/`none` parse to `Action::None`, a real
variant that *wins* resolution rather than an absence — so a user trying to
disable a default binding gets a **dead key**, not a fallthrough. #2030 added
the `"none"` alias precisely so people could "disable a default binding"; what
they get is silence. Arguably its own bug.

The workaround is to put the action at `global` yourself:

```json
{"key": "f", "modifiers": ["alt"], "action": "move_word_right",
 "args": {}, "when": "global"}
```

Confirmed working. Costs the `alt+f` File-menu shortcut (reach it via `Alt+E`
and arrow left) and shadows `prompt_move_word_right` in prompts.

**Correction.** An earlier version of this section blamed an override of mine —
I had mapped Eclipse's `EditorNextWord` onto `alt+Right` as `move_word_right`
where the base uses `move_word_end`, and assumed that caused the menu. It did
not. `alt+Right` never arrives at all, so both that binding and the base's were
equally inert; dropping mine changed nothing. The reasoning was wrong even
though the cleanup was harmless.

Two lessons worth more than the fix:

- **Reach for Debug Keyboard Events first.** A whole keymap extracted from the
  binary could not tell me which key was arriving. The editor's own debugger did
  it instantly, because it separates *what the terminal sent* from *what the
  keymap did with it*.
- **`macos` keymap key names are what fresh receives, not what you press.** On
  this platform `alt+b`/`alt+f` are the real word-motion keys; `alt+Left`/
  `alt+Right` are aspirational.

### `global` vs `normal`, and why `Ctrl+P` toggles but `Ctrl+T` doesn't

Observed at runtime: `Ctrl+P` pressed twice closes the picker; `Ctrl+T` pressed
twice does nothing. The keymap explains it exactly:

| Key      | Action                | `when`   | Second press                  |
|----------|-----------------------|----------|-------------------------------|
| `Ctrl+P` | `quick_open`          | `global` | Fires again → toggles closed  |
| `Ctrl+T` | `command_palette` `@` | `normal` | Dead — focus is in the prompt |

**`global` bindings stay live while a prompt or popup is open. `normal` ones
stop firing the moment focus leaves the buffer.** Only 12 of 279 bindings are
`global`, so this is deliberate and rare.

They *look* alike because both open a fuzzy picker — `Ctrl+T` carries
`filter: "@"` (go to symbol), which has nothing to show in a buffer without an
LSP, so it degrades to looking like the same list.

Consequence for this config: **all but one of the 18 overrides are `when:
"normal"`**, which is
what you want — `Ctrl+D` should not delete a line while typing in a search box.
But it also means none of them can close a prompt by being pressed twice. If a
binding ever needs to work *inside* prompts, it has to be `global` — which is
exactly why the new `Ctrl+Shift+P` palette binding is `global` and not `normal`.

### Decisions settled by that

- **`Ctrl+A`** is no longer an open question. The `macos` base already binds it
  to `move_line_start` — micro's `StartOfLine`, exactly what the terminal hands
  expect. Leaving it unbound was right, and there's nothing to decide: Eclipse's
  select-all loses, and it loses to a default rather than to a choice.

### Decisions still open
- **`Ctrl+H`** — Eclipse `Find`. Left alone, but the reason given earlier ("it's
  fresh's Show Keybindings") was **wrong**: `show_keyboard_shortcuts` has no
  binding in any preset, and `Ctrl+H` is `delete_word_backward` in `normal`. So
  rebinding it costs a word-delete, not the help hatch. Still a real cost, since
  `Ctrl+H` is the readline word-erase your hands already know.

Two more docs claims that the keymap contradicts, worth knowing before trusting
the docs elsewhere:

- **`Ctrl+T` is not the general command palette** — it is `command_palette`
  with `args: {"filter": "@"}`, i.e. **Go to Symbol**. The *unfiltered* palette
  is unbound entirely. `Ctrl+P` is `quick_open`, which is what you actually
  reach for, and `fresh.d.ts` itself calls that "the command palette (Ctrl+P)".
  An earlier version of this note claimed the palette was `Ctrl+T` — wrong, and
  a good example of reading an action name without reading its `args`.
- **`Ctrl+H` does not show keybindings.** `show_keyboard_shortcuts` is
  palette-only; nothing binds it.

## Config tracking

**The whole directory is symlinked**, not individual files:

```sh
ln -s ~/modev/agent-rig/terminal/fresh ~/.config/fresh   # install.sh does this
```

**This is not a style choice — a file symlink does not survive.** `config_io.rs`
`write_clean_value_to_path` saves via temp-file-plus-rename:

```rust
let tmp = path.with_extension("json.tmp");
std::fs::write(&tmp, output)?;
std::fs::rename(&tmp, path)?;   // path is the symlink → replaced by a real file
```

`rename` onto a symlink replaces the **link** with a regular file. So every
in-app settings change silently detached `~/.config/fresh/config.json` from
this repo, and edits here stopped reaching the editor. That happened twice
before it was understood, and it fails *silently* — the file still exists and
still looks right.

Symlinking the directory fixes it: the temp+rename then happens *inside* the
real directory, and the directory link is never the rename target.

The generated contents therefore land under this repo and are gitignored:
`logs/`, `types/`, `tsconfig.json`, `plugins/` (installed packages, plus a
cloned registry index that is itself a git repo), and `*.json.tmp`.

Two things fresh's writer does deliberately, worth knowing when reading a diff:

- **It preserves comments** (`reconcile_preserving_comments`), so the `comment`
  fields here survive a round-trip. An earlier version of this note claimed the
  opposite and used it to rule fresh out as the author of a mystery edit —
  wrong, and it cost real time.
- **It strips empty defaults** (`strip_empty_defaults`), so `"args": {}`
  disappears from bindings it rewrites. That is normal, not corruption.

Diagnosing "my setting didn't stick" or "my binding isn't working":

```sh
ls -ld ~/.config/fresh        # still a symlink?
fresh --cmd config show       # what fresh ACTUALLY loads — trust this, not the file
```

`fresh --safe` skips `init.ts` and all plugins — the recovery hatch if the
config wedges.

**There is no `init.ts` here any more.** It held only the rewrap plugin, which
now installs from [chrismo/fresh-plugins](https://github.com/chrismo/fresh-plugins).
Only `config.json`, `README.md` and `.gitignore` are tracked here. If personal
glue is ever needed, `~/.config/fresh/init.ts` is the place — but a *shareable*
plugin belongs in the plugins repo.

## Open items

- [ ] **`Alt+G` / `Alt+H` in Live Grep** — expect the Go / Help menus to open
      instead of toggling regex / ignored-files. Confirms three of the four
      shadowing collisions for [#2941](https://github.com/sinelaw/fresh/issues/2941),
      which currently marks them inferred.
- [x] **Does `config.json` hot-reload from disk?** No (0.5.13, 2026-12-25).
      `Alt+9` was added while the daemon ran; it stayed dead there, even in a
      new window. No palette command reloads it. See
      [Loading it](#loading-it-restart-or-the-palette).
- [ ] **Verify `F7` parses.** `ShowUsages` uses `ctrl+alt+F7`, but `F7` and
      `F11` appear in *no* preset while every other F-key does. A bad key name
      fails silently. Fallback: `lsp_references` is also on `Shift+F12`.
- [ ] Two-step undo on rewrap — no grouping API exists; upstream question
- [ ] Call hierarchy — genuinely absent; upstream issue, or a plugin
- [ ] Pane auto-sizing — genuinely absent; the split actions are scriptable
- [x] `Ctrl+'` / `Ctrl+;` no longer shadowed dead — **fixed in config on
      0.5.1** (see the collisions section): the #2941 order change flipped the
      collision so the macos error-jump bindings won in normal buffers and the
      file/buffer pickers only fired in markdown mode. Now overridden at
      `@normal`. `F8` / `Shift+F8` unchanged.
- [ ] Single-buffer `save` has no key — `Ctrl+S` is `save_all`

Settled: the keymap and its base, `Ctrl+D`/`Ctrl+Shift+D`, `Ctrl+A`, the config
symlink, the rewrap plugin and its keybinding, the registry search, and git.

## Sources

- Binary-embedded keymaps and action table (`strings`, done on 0.4.7) —
  authoritative, and where the docs and this note disagree, trust this
- [Editing](https://getfresh.dev/docs/features/editing),
  [Navigation](https://getfresh.dev/docs/features/navigation),
  [LSP](https://getfresh.dev/docs/features/lsp),
  [Git](https://getfresh.dev/docs/features/git),
  [Keyboard Config](https://getfresh.dev/docs/configuration/keyboard)
- `~/.config/fresh/types/fresh.d.ts` — plugin API only, not the config schema
