#!/usr/bin/env bash
# One-time Telegram setup for phone push. Run interactively: ./setup_telegram.sh
# Prompts for your BotFather token, auto-discovers your chat id after you message
# the bot once, writes the config, and sends a test push.
set -u
CONF_DIR="${HOME}/.config/claude-handover"
CONF="${HANDOFF_TELEGRAM_CONFIG:-${CONF_DIR}/telegram.json}"
mkdir -p "$(dirname "$CONF")"
PY="$(command -v python3 || command -v python)"

echo "── Telegram setup ──"
echo "1) In Telegram, message @BotFather → /newbot → follow prompts → copy the token."
printf "Paste the bot token: "
read -r TOKEN
[ -n "$TOKEN" ] || { echo "no token, aborting"; exit 1; }

echo
echo "2) Open Telegram and send your new bot ANY message (e.g. 'hi')."
printf "Press Enter once you've sent it… "
read -r _

CHAT="$(curl -s "https://api.telegram.org/bot${TOKEN}/getUpdates" \
    | "$PY" -c 'import json,sys
d=json.load(sys.stdin)
ids=[u["message"]["chat"]["id"] for u in d.get("result",[]) if "message" in u]
print(ids[-1] if ids else "")')"

if [ -z "$CHAT" ]; then
    echo "✗ Could not find a chat id. Make sure you messaged the bot, then re-run."
    exit 1
fi

printf '{"bot_token": "%s", "chat_id": "%s"}\n' "$TOKEN" "$CHAT" > "$CONF"
chmod 600 "$CONF"
echo "✓ wrote $CONF (chat_id=$CHAT)"

echo "3) Sending a test push…"
if curl -fsS -X POST "https://api.telegram.org/bot${TOKEN}/sendMessage" \
        --data-urlencode "chat_id=${CHAT}" \
        --data-urlencode "text=✅ claude-handover: phone push wired up." >/dev/null; then
    echo "✓ Test push sent — check your phone. You're done."
else
    echo "✗ Test push failed. Double-check the token."
    exit 1
fi
