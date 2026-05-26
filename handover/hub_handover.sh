#!/usr/bin/env bash
# Hub-model handover helper — relays a Claude Code session laptop <-> phone.
#
# The hub repo (default ~/handoff-hub, override with $HANDOFF_HUB) is the ONE
# repo always connected to your phone's Claude Code. This relays work from ANY
# source repo into the hub and lands phone results back — so the phone never
# needs access to the real repo.
#
# Subcommands:
#   stage <source_repo_or_dir> -- <file1> <file2> ...
#       Rebuild hub current/ from the source: source-repo.txt, changes.patch
#       (git diff HEAD, if it's a git repo), and copies of the listed files
#       into current/files/ (relative paths preserved). Write current/CONTEXT.md
#       + current/HANDOVER.md yourself after this.
#   ship "<commit message>"
#       Commit everything under the hub and push (pull --rebase retry on reject).
#   land <source_repo_or_dir>
#       Merge the phone's draft PR into the hub, then copy back ONLY the files
#       the phone changed (never clobbers untouched files; both-sides edits land
#       as <file>.fromphone), and print PHONE_OUTPUT.md.
set -euo pipefail

HUB="${HANDOFF_HUB:-$HOME/handoff-hub}"
[ -d "$HUB/.git" ] || { echo "hub repo not found at $HUB (set \$HANDOFF_HUB)" >&2; exit 1; }

cmd="${1:-}"; shift || true

case "$cmd" in
  stage)
    SRC="$1"; shift
    [ "${1:-}" = "--" ] && shift || true
    [ -d "$SRC" ] || { echo "source dir not found: $SRC" >&2; exit 1; }
    if git -C "$SRC" rev-parse --git-dir >/dev/null 2>&1; then
      BRANCH="$(git -C "$SRC" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '(detached)')"
      BASE="$(git -C "$SRC" rev-parse HEAD 2>/dev/null || echo '(no commits)')"
      ISGIT=1
    else
      BRANCH='(not a git repo)'; BASE='-'; ISGIT=0
    fi
    CUR="$HUB/current"
    rm -rf "$CUR"; mkdir -p "$CUR/files"
    {
      echo "repo: $(basename "$SRC")"
      echo "path: $SRC"
      echo "branch: $BRANCH"
      echo "base: $BASE"
      echo "staged_at: $(date '+%Y-%m-%d %H:%M %Z')"
    } > "$CUR/source-repo.txt"
    if [ "$ISGIT" = 1 ]; then
      git -C "$SRC" diff HEAD > "$CUR/changes.patch" 2>/dev/null || : > "$CUR/changes.patch"
    else
      : > "$CUR/changes.patch"
    fi
    n=0
    for f in "$@"; do
      rel="$f"; case "$f" in "$SRC"/*) rel="${f#"$SRC"/}";; esac
      if [ -f "$SRC/$rel" ]; then
        mkdir -p "$CUR/files/$(dirname "$rel")"
        cp "$SRC/$rel" "$CUR/files/$rel"
        n=$((n+1))
      else
        echo "  (skip, not found: $rel)" >&2
      fi
    done
    : > "$CUR/PHONE_OUTPUT.md"
    echo "staged $n file(s) from $SRC into $CUR"
    ;;

  ship)
    MSG="${1:-handoff: update}"
    cd "$HUB"
    git add -A
    git commit -q -m "$MSG" 2>/dev/null || echo "(nothing new to commit)"
    if ! git push -q origin HEAD 2>/dev/null; then
      echo "push rejected — pulling --rebase and retrying" >&2
      git pull --rebase -q origin main || { git rebase --abort 2>/dev/null || true; echo "rebase conflict — resolve in $HUB" >&2; exit 1; }
      git push -q origin HEAD
    fi
    echo "hub pushed"
    ;;

  land)
    SRC="$1"
    cd "$HUB"
    git fetch -q origin --prune 2>/dev/null || true
    PRE="$(git rev-parse origin/main 2>/dev/null || git rev-parse HEAD)"
    # Phone (Claude Code cloud) sessions open a DRAFT PR on their own branch and
    # never push to main. Mark the newest open PR ready, merge it, delete branch.
    PRNUM="$(gh pr list --state open --json number,createdAt -q 'sort_by(.createdAt)|last|.number' 2>/dev/null || true)"
    if [ -n "${PRNUM:-}" ]; then
      echo "phone PR #$PRNUM → marking ready + merging into main"
      gh pr ready "$PRNUM" 2>/dev/null || true
      gh pr merge "$PRNUM" --merge --delete-branch 2>/dev/null \
        || echo "  (couldn't auto-merge PR #$PRNUM — merge it manually, then re-run land)"
    else
      echo "(no open phone PR found)"
    fi
    git pull -q origin main 2>/dev/null || true
    POST="$(git rev-parse HEAD)"
    CUR="$HUB/current"
    # Copy back ONLY files the phone actually changed (never clobber untouched
    # files). Diff current/files/ between hub main before vs after the phone merge.
    CHANGED="$(git diff --name-only "$PRE" "$POST" -- current/files/ 2>/dev/null || true)"
    if [ -z "$CHANGED" ]; then
      echo "phone changed no snapshot files — nothing copied into $SRC"
    else
      printf '%s\n' "$CHANGED" | while IFS= read -r p; do
        [ -n "$p" ] || continue
        rel="${p#current/files/}"; srcfile="$SRC/$rel"
        baseline="$(git show "$PRE:$p" 2>/dev/null || true)"
        if [ -f "$srcfile" ] && [ "$(cat "$srcfile")" != "$baseline" ]; then
          mkdir -p "$(dirname "$srcfile")"; cp "$HUB/$p" "$srcfile.fromphone"
          echo "⚠ conflict: $rel changed on BOTH sides — phone's version saved as $rel.fromphone (merge by hand)"
        else
          mkdir -p "$(dirname "$srcfile")"; cp "$HUB/$p" "$srcfile"
          echo "landed: $rel"
        fi
      done
    fi
    if [ -s "$CUR/PHONE_OUTPUT.md" ]; then
      echo "--- current/PHONE_OUTPUT.md ---"; cat "$CUR/PHONE_OUTPUT.md"
    else
      echo "(no PHONE_OUTPUT.md content)"
    fi
    ;;

  *)
    echo "usage: hub_handover.sh {stage <src> -- <files...> | ship \"<msg>\" | land <src>}" >&2
    exit 2 ;;
esac
