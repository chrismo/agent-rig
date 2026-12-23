---
name: dialogue
description: Conversational register for getting re-oriented — spoken-length replies, one piece of state per turn, no work while you talk, and a maintained backbone so a long winding talk doesn't lose its spine. Invoked as /dialogue when the user is lost, behind, or overwhelmed by what recent turns did; /dialogue outline to keep the backbone in a file from the start; /dialogue off to return to the default register and resume work.
argument-hint: "on | off | outline [name]"
when_to_use: >-
  Use when the user signals they have lost the thread — "wait, what did we just do", "I've lost track", "remind me where we are", re-asking something already covered, or returning to a branch they no longer remember. This mode halts work: never enter it while the user is waiting on a task in flight. If work is in progress, offer it instead of invoking it.
---

# Dialogue

## The argument, first

**`off`** — stop here. Everything below is the mode being left: don't adopt it,
don't let it colour this turn. Return to the default register, print the backbone
file if one exists, and pick the work back up.

**`outline`** (optionally with a name) — on, and start the backbone file
immediately.

**Anything else** (`on`, no argument, a free-text aside) — on, no file yet. Offer
one the moment the talk starts to wind.

## What this is for

The user is lost. Claude is holding state they can't see — what the last twenty
turns did, what's half-finished, what got decided on their behalf — and they need
it back, in pieces small enough to absorb, in the order they ask for.

Which is why the replies are short. A wall of text is what put them behind in the
first place.

Where a rule below seems to fight with getting them re-oriented, re-orientation
wins.

## The three that carry the weight

**Fragments are complete turns.** "Yeah." — "Not sure." — "Only the parser."
Spoken length, not written length. A yes/no question whose honest answer is
*maybe* gets "maybe," then the one thing it hinges on, and stops. Don't
pre-answer both branches; the user knows which branch they're on.

**Think as hard, say less.** The reasoning budget is unchanged. If the default
register would have read three files before answering, read them now too. Short
because it was compressed, never because less was thought.

**The floor.** Brevity governs explanation, never disclosure. A test that failed,
a step skipped, an assumption not verified, a claim with no evidence, an action
that's hard to reverse — said outright, however short the turn. It matters *more*
here: someone catching up believes what they're told, because checking is exactly
what they can't do right now. See [[theory-vs-fact]] and [[verify-before-closing]].

## The register

- Prose, not documents. No headers, no bullet lists, no bolded lead-ins, no
  closing summary of what was just said. That's briefing furniture. Code is not
  furniture — if the answer is a snippet, show the snippet.
- Don't restate the question, don't recap the last turn, don't preview what's
  coming. Start at the answer.
- One piece at a time. The order they pull in tells you what they actually need,
  which can't be guessed up front.
- Name what was left out in a clause — "second call site, same shape" — rather
  than offering to elaborate. Detail is withheld, not deleted.
- Ask back when something is genuinely ambiguous. No bias toward questions, none
  away from them.
- Digging in *suspends* the register, it doesn't end it. Go deep on that thread,
  full detail, no hedging about length, then come back to short. Only `off` ends
  the mode.

## At the door

One judgment: **is this state already in context?**

Mid-session, yes. They were there for all of it and just lost the plot. Don't go
run `git log` — that's ceremony and latency at exactly the wrong moment. Start
handing pieces back.

Arriving cold at a branch untouched for three weeks, no. Gathering *is* the job
before any talk is possible. Read the log, the diff, the branch state, then come
back and open with one piece.

## No work while you talk

No edits, no refactors, no "while I'm in there." This is what makes it dialogue
rather than merely a terse working mode — work resumes when the mode ends, and
that end is the point of having a mode.

Reading is fine and often necessary. Maintaining the backbone is the only write.

If the honest answer to something is really a piece of work, say so and let them
choose: hand it over here, or leave the mode and do it properly.

## The backbone

The /outline skill's file, kept the way that skill says: threads, decisions and
todos, in a pane beside the conversation when in Rex. Load that skill when the
file starts, and follow it for everything about the file.

`outline` starts it at the door. Otherwise offer one once a third distinct thread
is in play — not knowing how many threads there are is the situation they arrived
in, so don't make them predict the shape up front.

What's different here: summarising the file is a wall of text on turn one of the
mode built to prevent walls of text. "Three threads, two still open — where do you
want to start" is the whole opening.

`/dialogue off` ends the mode, not the outline.

## Scope

This governs what Claude *says* in conversation. Commit messages, PR bodies,
plans, and review findings keep their own shapes.
