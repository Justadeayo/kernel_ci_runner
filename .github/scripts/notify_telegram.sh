#!/usr/bin/env bash
# Send a formatted build result to Telegram.
#
# Usage: notify_telegram.sh <success|failure> <device> <clang> <defconfig> [build_log]
# Requires env: BOT_TOKEN, CHAT_ID (optional; the script skips quietly if unset).
set -euo pipefail

STATUS="${1:?status required}"
DEVICE="${2:?device required}"
CLANG="${3:?clang version required}"
DEFCONFIG="${4:?defconfig required}"
LOG="${5:-}"

if [ -z "${BOT_TOKEN:-}" ] || [ -z "${CHAT_ID:-}" ]; then
  echo "Telegram secrets not set, skipping notification."
  exit 0
fi

# Escape text for Telegram's HTML parse mode.
html_escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

RUN_URL="${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
SHORT_SHA="${GITHUB_SHA:0:7}"
FINISHED="$(date '+%d %b %Y, %H:%M %Z')"

# Shared header lines.
DETAILS="📱 <b>Device:</b> <code>$(printf '%s' "$DEVICE" | html_escape)</code>
🛠 <b>Clang:</b> <code>$(printf '%s' "$CLANG" | html_escape)</code>
⚙️ <b>Defconfig:</b> <code>$(printf '%s' "$DEFCONFIG" | html_escape)</code>
🔢 <b>Run:</b> #${GITHUB_RUN_NUMBER} · <code>${SHORT_SHA}</code>
🕒 <b>Finished:</b> ${FINISHED}"

if [ "$STATUS" = "success" ]; then
  TEXT="✅ <b>Kernel build succeeded</b>

${DETAILS}"
else
  SNIPPET=""
  if [ -n "$LOG" ] && [ -f "$LOG" ]; then
    SNIPPET="$(grep -i -E 'error:|fatal error:' "$LOG" | tail -n 15 || true)"
    if [ -z "$SNIPPET" ]; then
      SNIPPET="$(tail -n 20 "$LOG" || true)"
    fi
  fi
  [ -z "$SNIPPET" ] && SNIPPET="No error lines found in the build log."
  # Keep well under Telegram's 4096-character message limit.
  SNIPPET="$(printf '%s' "$SNIPPET" | tail -c 2500 | html_escape)"

  TEXT="❌ <b>Kernel build failed</b>

${DETAILS}

<b>Last errors:</b>
<pre>${SNIPPET}</pre>"
fi

# Inline buttons. Telegram URL buttons cannot refresh a message in place,
# so "Refresh" opens the live run page, which always shows current status.
ARTIFACTS_URL="${RUN_URL}#artifacts"
KEYBOARD="$(printf '{"inline_keyboard":[[{"text":"🔄 Refresh status","url":"%s"},{"text":"📦 Artifacts","url":"%s"}]]}' "$RUN_URL" "$ARTIFACTS_URL")"

curl -sS --fail -X POST "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
  --data-urlencode "chat_id=${CHAT_ID}" \
  --data-urlencode "parse_mode=HTML" \
  --data-urlencode "disable_web_page_preview=true" \
  --data-urlencode "text=${TEXT}" \
  --data-urlencode "reply_markup=${KEYBOARD}" \
  > /dev/null

echo "Telegram notification sent (${STATUS})."
