---
name: handover
description: Hand off ONE in-progress Claude Code session between your laptop and phone, repo-agnostically, via a single always-connected hub repo. "Move to phone" bundles this session's context + WIP diff + touched files from ANY laptop repo into the hub and pushes, then Telegrams a paste-ready prompt. The phone always opens the same hub session, works on the snapshot, and pushes back. "Back to laptop" lands the phone's edits into the real repo. Scoped to the single session it's invoked in (never git add -A in the source repo). Auto-trigger on phrases: "move to phone", "switch to phone", "handover", "back to laptop", "resume on laptop". Manually invokable via /handover.
---

# handover — laptop ↔ phone session baton pass (hub model)

Continue a Claude Code session on your phone (Claude Code iOS / web) when you
step away from the laptop, and pick it back up later — **regardless of which repo
you're working in on the laptop.**

## The two load-bearing facts (read first)

1. **GitHub is the only bridge.** Claude Code on the phone is a cloud session
   that can't see the laptop's disk. Anything it continues must be on GitHub.
2. **A phone session is bound to ONE connected repo and can't clone another.**
   No interactive HTTPS auth, no `ssh` in the sandbox; its GitHub MCP is scoped
   to the single repo it was started on.

## How the hub model squares those

Instead of handing off the *project* repo (which the phone usually can't reach),
every handover routes through **one dedicated repo that's permanently connected
to the phone** (the "hub"; local clone at `$HANDOFF_HUB`, default `~/handoff-hub`).
The phone *always* opens that same repo — it never cares which repo you were in
on the laptop. The laptop bundles the work into the hub; the phone works on the
snapshot and pushes back; the laptop lands it on return.

```
LAPTOP (any repo) ──"move to phone"──► hub/current/ {context, diff, files} ──push──►
   📱 ALWAYS opens the hub → edits current/files/ → writes PHONE_OUTPUT.md → push ──►
LAPTOP ──"back to laptop"──► land current/files/ back into the REAL repo
```

Tradeoff to honor: the phone works on a **snapshot**, so it can read/reason/
decide/edit-as-text but can't build or run the real project. That's the right
grain for phone work.

**Baton rule:** one driver at a time. After "move to phone", the laptop stops
working the same thread until "back to laptop" — otherwise the two diverge.
**Scope rule:** capture only the files THIS session touched — stage them by
explicit path; never `git add -A` in the source repo (a sibling session may have
unrelated WIP there).

**Prerequisite (one-time):** the hub repo must be connected to Claude Code web's
GitHub integration so the phone can open a session on it. See README → Setup.

## When this fires

- **Laptop → phone:** "move to phone" / "switch to phone" / "handover"
- **Phone → laptop:** "back to laptop" / "resume on laptop"

Detect direction from the phrase; infer from environment if ambiguous (in the
hub repo on a cloud session = phone side; a local repo = laptop side).

---

## Direction A — laptop → phone ("move to phone")

1. **Identify source + scope.** Source = the repo/dir this session's work lives
   in (usually cwd's repo root). Build the explicit list of files THIS session
   touched — that's the scope. Don't sweep.

2. **Bundle into the hub:**
   ```bash
   <skill-dir>/hub_handover.sh stage "<source repo abs path>" -- <file1> <file2> …
   ```
   Rebuilds `$HANDOFF_HUB/current/` with `source-repo.txt`, `changes.patch`
   (`git diff HEAD`), and copies of the listed files under `current/files/`.

3. **Write state into the hub:**
   - `current/CONTEXT.md` — conversation digest: decisions + *why*, dead-ends
     ruled out, constraints, current mental model.
   - `current/HANDOVER.md` — what you're building, Done, In flight, **the single
     next action for the phone**, gotchas. Point at `files/` and `source-repo.txt`;
     tell the phone to record results in `PHONE_OUTPUT.md`.

4. **Push the hub:**
   ```bash
   <skill-dir>/hub_handover.sh ship "handoff: <one-line summary>"
   ```

5. **Telegram the bootstrap prompt** (what you paste into the phone's hub
   session). Keep it < ~3500 chars:
   ```
   📱 Handoff — open your hub session on the phone, then:

   git checkout main && git pull
   Read current/CONTEXT.md (why) + current/HANDOVER.md (state + next action).

   The real work is in <source repo> (see current/source-repo.txt). You can't
   reach that repo — work on the SNAPSHOT in current/files/.

   Your next action: <single concrete step>

   When done: write current/PHONE_OUTPUT.md, then
   git add -A && git commit -m "phone: <what you did>" && git push
   (Pushing as a draft branch + PR is fine — the laptop merges it on return.)
   ```
   Send it:
   ```bash
   printf '%s' "<bootstrap prompt>" | <skill-dir>/send_telegram.sh
   ```

6. **Confirm.** Tell the user which repo to open on the phone (the hub), and that
   the laptop has handed off the baton — stop working this thread until "back to
   laptop".

---

## Direction B — phone → laptop ("back to laptop")

1. **Land the phone's work into the real repo:**
   ```bash
   <skill-dir>/hub_handover.sh land "<source repo abs path>"
   ```
   The phone opens a **draft PR** on its own branch (Claude Code cloud sessions
   don't push to `main`). `land` marks the newest open PR ready, merges it into
   the hub's `main`, then copies back **only the files the phone actually
   changed** (never clobbers untouched files; a file edited on both sides is
   saved as `<file>.fromphone`), and prints `PHONE_OUTPUT.md`.

2. **Review, don't auto-commit.** `git diff` in the source repo to show exactly
   what the phone changed. Summarize `PHONE_OUTPUT.md`.

3. **Continue** from there. The phone worked on a snapshot, so a human glance at
   the landed diff is warranted before committing.

---

## Guardrails (hard)

- **One session, scoped (never `git add -A` in the source repo).** Stage only the
  files THIS session touched, by explicit path. (Inside the hub repo, `git add -A`
  is fine — it only holds handoff content.)
- **Snapshot, not live.** The phone edits copies in `current/files/`; the laptop
  lands them back and you review. Don't claim the phone changed the real repo.
- **Best-effort delivery.** A missing Telegram config must not block the hub push
  — print the message for manual copy and continue. The hub git state is the
  source of truth.
- **Don't commit secrets.** If a staged/landed file looks sensitive (`.env`,
  keys), flag it rather than committing.
- **Keep the hub private.** In use it contains snapshots of your real work.
