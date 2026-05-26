# claude-handover

Continue a **Claude Code** session between your **laptop and phone** — from *any*
repo — and pick it back up later. A [Claude Code skill](https://docs.claude.com/en/docs/claude-code)
plus two small shell scripts.

You're coding on your laptop, you have to leave, you say **"move to phone."** The
work + the full context lands on your phone; you continue there. Say **"back to
laptop"** when you're back and it merges what the phone did into your real repo.

![claude-handover — laptop ↔ phone session relay](docs/architecture.png)

## Why it needs a "hub" repo

Two hard facts shape the design:

1. **GitHub is the only bridge.** Claude Code on the phone (iOS / web) is a cloud
   session — it can't see your laptop's disk. Anything it continues must be pushed.
2. **A phone session is bound to ONE connected repo and can't clone another.** Its
   sandbox has no interactive git auth and its GitHub access is scoped to the one
   repo it was started on.

So you can't just "open the phone on whatever repo you were in." Instead, **one
dedicated private repo (the hub) is permanently connected to your phone**, and
every handoff routes through it. The phone always opens that same repo. This makes
handover **repo-agnostic** — the phone never cares which repo you were in.

```
LAPTOP (any repo) ──"move to phone"──► hub/current/ {context, diff, files} ──push──►
   📱 ALWAYS opens the hub → edits the snapshot → writes PHONE_OUTPUT.md → push ──►
LAPTOP ──"back to laptop"──► merges the phone's PR, lands its changes into the real repo
```

The phone works on a **snapshot** of the files in play (read / reason / decide /
edit-as-text) — not a live checkout, so it can't build or run the project. That's
the right grain for phone work.

## What gets carried

`hub/current/` holds one handoff at a time:

| file | contents |
|---|---|
| `CONTEXT.md` | the conversation digest — decisions, *why*, dead-ends |
| `HANDOVER.md` | state + the single next action for the phone |
| `source-repo.txt` | the real repo / branch / base commit the work came from |
| `changes.patch` | your in-flight `git diff HEAD` (reference) |
| `files/` | copies of the files in play — the phone edits these |
| `PHONE_OUTPUT.md` | the phone writes its results here |

## Setup

```bash
git clone https://github.com/zenli0626/claude-handover.git
cd claude-handover
./install.sh            # symlinks the skill into ~/.claude/skills/handover
./setup_telegram.sh     # one-time phone push (BotFather token → auto chat id)
```

Then create your **private** hub repo and connect it to the phone:

```bash
# 1. make a PRIVATE repo on GitHub (e.g. handoff-hub), clone it locally
gh repo create handoff-hub --private --clone
cd handoff-hub && git checkout -b main
mkdir -p current/files && touch current/files/.gitkeep
git add -A && git commit -m "scaffold" && git push -u origin main

# 2. point the skill at it (add to your shell profile)
export HANDOFF_HUB="$HOME/handoff-hub"
```

3. **Connect the hub repo to Claude Code web** so your phone can open a session on
   it (authorize the Claude GitHub app for that repo). This is the one step that
   makes the phone able to reach the hub.

⚠️ **Keep the hub private.** In use it contains snapshots of your real work.

## Usage

In any Claude Code session on your laptop:

- **"move to phone"** — bundles this session's `{context + WIP diff + touched
  files}` into the hub, pushes, and Telegrams you a paste-ready prompt. Open your
  hub session on the phone and paste it.
- **"back to laptop"** — merges the phone's PR and lands only what it changed back
  into your real repo, for review.

## Configuration

| env var | default | purpose |
|---|---|---|
| `HANDOFF_HUB` | `~/handoff-hub` | local clone of your hub repo |
| `HANDOFF_TELEGRAM_CONFIG` | `~/.config/claude-handover/telegram.json` | bot token + chat id |
| `CLAUDE_SKILLS_DIR` | `~/.claude/skills` | where `install.sh` links the skill |

## Requirements

`git`, [`gh`](https://cli.github.com/) (authenticated), `curl`, `python3`, and
Claude Code on both laptop and phone.

## Notes & guardrails

- **Scope rule:** the skill stages only the files the current session touched, by
  explicit path — never `git add -A` in your source repo (so a parallel session's
  WIP isn't swept in).
- **Baton rule:** once a thread is handed off, don't keep editing those files on
  the laptop until you're back. A file edited on both sides lands as
  `<file>.fromphone` instead of being clobbered.

## License

MIT
