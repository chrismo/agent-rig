---
name: outline
description: "Keep a live outline of the session in a file while work carries on: threads, decisions, todos, shown in a pane beside the conversation in Rex. Invoked as /outline, with an optional topic, or the path of an existing outline to pick up; /outline off to stop. Use when the user asks for an outline to be kept, or when /dialogue needs its backbone file."
argument-hint: "[topic | path/to/outline.md | off]"
---

# Outline

A standing instruction for the rest of the session: keep one small file true.
Nothing else changes. Work carries on, and replies keep their usual shape.

## The argument, first

**`off`** — stop updating the file, and say where it is. Leave the pane open.

**A path to an existing file** — read it, show it, and carry on from its threads
and decisions. Update that file in place.

**Anything else** — start `outline.md` in the session scratchpad. A topic is the
first line of the outline. It dies with the session, which is right for most of
them; if the user wants to keep it, move it where they say and update it there.

**What goes in at the start** is what's already in this conversation. Partway
through a session, that's the whole of it so far. In a new one it's the topic or
nothing. Don't read git history or guess a plan to fill it.

Then one line, "Outline's open", and on with whatever was asked.

## Show it, when in Rex

If `$REX_BLOCK` is set, open the file beside the conversation, once:

```bash
rex block new -b "$REX_BLOCK" --split=right --ratio 35 --focus=false \
  org.clabs.dialogue.outline "{\"path\":\"ABSOLUTE PATH TO THE FILE\",\"agent\":\"$REX_BLOCK\"}"
```

It prints the new block's ID; keep it. The pane follows the file, so writing the
file is all it takes to update it. If the command fails (an older Rex, or no
plugin), carry on with just the file and don't raise it.

Enter in the pane copies the selected line and goes back to `agent`, so a pasted
line may be one the user picked there.

When the user points instead of naming something ("this one", "back to that"),
ask the block before asking them:

```bash
rex block call -b BLOCK selected
```

It returns the item's text, section, line, and the items it sits `under`.

## Keep it current

**Before ending a turn, ask whether the file is still true.** If something was
decided, finished, started or dropped, write it before replying. This is the
rule that decays first, and a pane that's out of date is worse than none,
because it's believed. Plenty of turns change nothing; leave the file alone then.

**Record a decision the turn it's made.** Not reconstructed at the end from forty
turns of detour; that reconstruction is the exact failure this prevents.

**Move the `(now)` mark when the conversation moves.** It goes on the one outline
item being worked on, and nowhere else. The pane opens that thread and folds the
others, so a mark left behind hides the thread everyone is in. Take it off when
nothing is in hand.

**Write the spine early**, as soon as the shape is visible, usually two or three
exchanges in. Its job is to survive the winding, so it has to exist first.

**When a premise dies, revise what hung off it.** Edit the line, or strike it.
Appending a correction underneath the thing it corrects is replaying the
transcript, which is the whole thing being avoided.

**Re-read it after a long detour**, before answering. The winding pollutes both
sides; Claude drifts down the rabbit hole too.

**Don't read it back, and don't narrate the writes.** The user can see it.

## Shape

Three sections, any of which may be empty:

```markdown
# Outline
- a thread
  - what's being worked on (now)
  - something unsettled (open)

# Decisions
- what got settled

# Todos
- [ ] work that fell out
- [x] work that's done
```

The pane highlights `(open)` and `(now)`, and folds finished todos into one line,
so write them that way, and leave finished todos in the file.
Keep items to a line or so: it's a narrow pane, and the detail is in the
conversation.

**Mark what's soft; unmarked means established.** Tag only the assumed and the
inferred. "We verified this" and "I assumed this and nobody pushed back" are
different objects, and a flat list flattens them into one bullet. But tagging
every line is wallpaper, and wallpaper conventions get dropped silently.

The honest limit: a database cannot fail to invalidate. Claude can, silently, and
a stale line looks exactly as confident as a fresh one. When the user says "wait,
didn't we rule that out?", the hand-rolled version has found its ceiling.
