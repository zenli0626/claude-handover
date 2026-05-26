#!/usr/bin/env bash
# Send a plain-text message to your phone via a Telegram bot.
# Config (created by setup_telegram.sh):
#   ~/.config/claude-handover/telegram.json  ->  {"bot_token": "...", "chat_id": "..."}
#   (override path with $HANDOFF_TELEGRAM_CONFIG)
#
# Usage:
#   send_telegram.sh "message text"          # text as arg
#   echo "message text" | send_telegram.sh   # text on stdin (preferred, multiline)
#
# Degrades gracefully: if config is missing, prints the message to stdout and
# exits 0 so the handover still completes (you just copy it manually).
set -u
CONF="${HANDOFF_TELEGRAM_CONFIG:-$HOME/.config/claude-handover/telegram.json}"

if [ "$#" -ge 1 ]; then MSG="$1"; else MSG="$(cat)"; fi

if [ ! -f "$CONF" ]; then
    echo "⚠ Telegram not configured ($CONF). Copy this message manually:" >&2
    echo "────────────────────────────────────────" >&2
    printf '%s\n' "$MSG"
    echo "────────────────────────────────────────" >&2
    echo "(Run setup_telegram.sh to wire phone push.)" >&2
    exit 0
fi

PY="$(command -v python3 || command -v python)"
TOKEN="$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["bot_token"])' "$CONF")"
CHAT="$("$PY" -c 'import json,sys; print(json.load(open(sys.argv[1]))["chat_id"])' "$CONF")"

# Telegram caps messages at 4096 chars; truncate defensively so a send never fails.
MAX=4000
if [ "${#MSG}" -gt "$MAX" ]; then
    MSG="${MSG:0:$MAX}
…[truncated — full state in HANDOVER.md on the hub branch]"
fi

if curl -fsS -X POST "https://api.telegram.org/bot${TOKEN}/sendMessage" \
        --data-urlencode "chat_id=${CHAT}" \
        --data-urlencode "text=${MSG}" \
        --data-urlencode "disable_web_page_preview=true" >/dev/null; then
    echo "✓ Handover message sent to your phone (Telegram)."
else
    echo "✗ Telegram send failed. Copy this message manually:" >&2
    echo "────────────────────────────────────────" >&2
    printf '%s\n' "$MSG"
    echo "────────────────────────────────────────" >&2
    exit 1
fi
