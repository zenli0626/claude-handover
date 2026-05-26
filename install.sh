#!/usr/bin/env bash
# Install the handover skill into ~/.claude/skills/ and make the scripts runnable.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
SKILLS_DIR="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"

mkdir -p "$SKILLS_DIR"
chmod +x "$HERE/handover/"*.sh "$HERE/setup_telegram.sh" 2>/dev/null || true

DEST="$SKILLS_DIR/handover"
if [ -e "$DEST" ] && [ ! -L "$DEST" ]; then
  echo "✗ $DEST already exists and isn't a symlink — move it aside first." >&2
  exit 1
fi
ln -sfn "$HERE/handover" "$DEST"
echo "✓ linked $DEST → $HERE/handover"

echo
echo "Next steps:"
echo "  1. ./setup_telegram.sh                  # wire phone push (one-time)"
echo "  2. Create a PRIVATE hub repo on GitHub, clone it, and set:"
echo "       export HANDOFF_HUB=\"\$HOME/handoff-hub\"   # in your shell profile"
echo "     Scaffold it: mkdir -p \"\$HANDOFF_HUB/current/files\" && touch \"\$HANDOFF_HUB/current/files/.gitkeep\""
echo "     then commit + push."
echo "  3. Connect that hub repo to Claude Code web so your phone can open it."
echo "  4. In a Claude Code session, say \"move to phone\"."
