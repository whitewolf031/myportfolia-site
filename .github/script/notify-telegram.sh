#!/usr/bin/env bash
set -euo pipefail

# Required:
# TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID REPO REPO_URL BRANCH BRANCH_URL
# ACTOR ACTOR_URL COMMIT_URL RUN_URL WORKFLOW
#
# Optional:
# TELEGRAM_THREAD_ID (shaxsiy chat uchun kerak emas) COMMIT_MSG CI_RESULT BACKEND BOT FRONTEND DATABASE DOCKER_BUILD DEPLOY
# GH_TOKEN RUN_ID ENVIRONMENT

escape_html() {
  printf '%s' "${1:-}" |
    sed -e 's/\&/\&amp;/g' \
        -e 's/</\&lt;/g' \
        -e 's/>/\&gt;/g' \
        -e 's/"/\&quot;/g'
}

icon() {
  case "$1" in
    success) echo "✅" ;;
    failure) echo "❌" ;;
    cancelled) echo "⏹" ;;
    skipped) echo "⏭" ;;
    *) echo "❔" ;;
  esac
}

for VAR in TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID REPO REPO_URL BRANCH BRANCH_URL \
           ACTOR ACTOR_URL COMMIT_URL RUN_URL WORKFLOW; do
  if [ -z "${!VAR:-}" ]; then
    echo "::error::$VAR is missing"
    exit 1
  fi
done

SAFE_REPO=$(escape_html "$REPO")
SAFE_BRANCH=$(escape_html "$BRANCH")
SAFE_ACTOR=$(escape_html "$ACTOR")
SAFE_COMMIT_MSG=$(escape_html "$(printf '%s' "${COMMIT_MSG:-Commit}" | head -n 1)")

STAGES=""
FAILED_STAGES=""
ALL_RESULTS="${CI_RESULT:-} ${BACKEND:-} ${BOT:-} ${FRONTEND:-} ${DATABASE:-} ${DOCKER_BUILD:-} ${DEPLOY:-}"

add_stage() {
  local result="${1:-}"
  local label="$2"

  [ -z "$result" ] && return 0

  STAGES+="$(icon "$result") ${label}: ${result^^}"$'\n'

  if [[ "$result" == "failure" || "$result" == "timed_out" ]]; then
    FAILED_STAGES+="${label}, "
  fi
}

add_stage "${CI_RESULT:-}" "CI"
add_stage "${BACKEND:-}" "Backend"
add_stage "${BOT:-}" "Bot"
add_stage "${FRONTEND:-}" "Frontend"
add_stage "${DATABASE:-}" "Database"
add_stage "${DOCKER_BUILD:-}" "Docker Build"
add_stage "${DEPLOY:-}" "Deploy"

if [ -n "$FAILED_STAGES" ]; then
  STATUS="❌ <b>${WORKFLOW} FAILED</b>"
elif [[ "$ALL_RESULTS" == *cancelled* ]]; then
  STATUS="⏹ <b>${WORKFLOW} CANCELLED</b>"
elif [[ "$ALL_RESULTS" == *skipped* ]]; then
  STATUS="⏭ <b>${WORKFLOW} SKIPPED</b>"
else
  STATUS="✅ <b>${WORKFLOW} SUCCESS</b>"
fi

ERRORS=""

# Failed jobs and steps from GitHub Actions
if [ -n "${GH_TOKEN:-}" ] && [ -n "${RUN_ID:-}" ] && command -v gh >/dev/null 2>&1; then

  FAILED=$(gh api "repos/${REPO}/actions/runs/${RUN_ID}/jobs" \
    --jq '.jobs[] | select(.conclusion=="failure") |
    "\(.name)\t\([.steps[] | select(.conclusion=="failure") | .name] | join(", "))"' \
    2>/dev/null || true)

  while IFS=$'\t' read -r JOB_NAME STEP_NAME; do
    [ -z "$JOB_NAME" ] && continue

    ERRORS+=$'\n'"❌ <b>$(escape_html "$JOB_NAME")</b>"

    if [ -n "$STEP_NAME" ]; then
      ERRORS+=$'\n'"Failed step: $(escape_html "$STEP_NAME")"
    fi
    ERRORS+=$'\n'
  done <<< "$FAILED"
fi

TEXT=$(cat <<EOF
${STATUS}

📦 Repo: <a href="${REPO_URL}">${SAFE_REPO}</a>
🌿 Branch: <a href="${BRANCH_URL}">${SAFE_BRANCH}</a>
👤 By: <a href="${ACTOR_URL}">${SAFE_ACTOR}</a>
📝 Commit: <a href="${COMMIT_URL}">${SAFE_COMMIT_MSG}</a>

${ENVIRONMENT:+🌍 Environment: $(escape_html "$ENVIRONMENT")}

${STAGES}
${ERRORS}

🔗 <a href="${RUN_URL}">View GitHub Actions Run</a>
EOF
)

ARGS=(
  --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}"
  --data-urlencode "parse_mode=HTML"
  --data-urlencode "disable_web_page_preview=true"
  --data-urlencode "text=${TEXT}"
)

if [ -n "${TELEGRAM_THREAD_ID:-}" ]; then
  ARGS+=(--data-urlencode "message_thread_id=${TELEGRAM_THREAD_ID}")
fi

RESPONSE_FILE=$(mktemp)
trap 'rm -f "$RESPONSE_FILE"' EXIT

HTTP_STATUS=$(curl -sS --retry 3 --retry-delay 2 --max-time 30 \
  -o "$RESPONSE_FILE" \
  -w "%{http_code}" \
  -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
  "${ARGS[@]}") || HTTP_STATUS="000"

echo "HTTP_STATUS:${HTTP_STATUS}"

if [ "$HTTP_STATUS" != "200" ]; then
  echo "::error::Telegram sendMessage failed: $(cat "$RESPONSE_FILE")"
  exit 1
fi
