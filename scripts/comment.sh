#!/usr/bin/env bash
#
# comment.sh — post the Markdown report of gomagi on the pull request of the
# workflow run, or rewrite the comment an earlier run posted.
#
# It never fails the job: a report or a comment it cannot write is a
# warning. It posts nothing outside a pull request, on a pull request from a
# fork, whose token cannot write, or for a commit that is no longer the head
# of the pull request, so a slow older run does not replace the verdict of a
# newer one.
#
# Inputs (environment): INPUT_REPORT, GH_TOKEN, and what GitHub Actions sets:
# GITHUB_EVENT_PATH, GITHUB_REPOSITORY, GITHUB_OUTPUT.
#
set -uo pipefail

# The first line of every report gomagi writes, which finds its comment.
marker='<!-- gomagi -->'

warn() {
  echo "::warning title=gomagi comment::$*"
}

main() {
  local report="${INPUT_REPORT:-report.md}"
  if [ ! -f "$report" ]; then
    warn "no report at ${report}: run gomagi with --output ${report} before this step"
    return 0
  fi
  if [ "$(head -n 1 "$report")" != "$marker" ]; then
    warn "${report} is not a Markdown report of gomagi"
    return 0
  fi
  local number head_sha head_repo
  number="$(jq -r '.pull_request.number // empty' "${GITHUB_EVENT_PATH:-/dev/null}" 2>/dev/null)"
  if [ -z "$number" ]; then
    echo "Not a pull request: no comment."
    return 0
  fi
  head_sha="$(jq -r '.pull_request.head.sha // empty' "$GITHUB_EVENT_PATH")"
  head_repo="$(jq -r '.pull_request.head.repo.full_name // empty' "$GITHUB_EVENT_PATH")"
  if [ "$head_repo" != "$GITHUB_REPOSITORY" ]; then
    echo "A pull request from ${head_repo:-a fork}: its token cannot comment, so the report is only in the job summary."
    return 0
  fi
  local current
  if ! current="$(gh api "repos/${GITHUB_REPOSITORY}/pulls/${number}" --jq .head.sha)"; then
    warn "could not read pull request #${number}"
    return 0
  fi
  if [ "$current" != "$head_sha" ]; then
    echo "The head of #${number} moved from ${head_sha} to ${current}: a newer run comments."
    return 0
  fi
  local found id url
  if ! found="$(gh api --paginate "repos/${GITHUB_REPOSITORY}/issues/${number}/comments" \
    --jq "[.[] | select(.body | startswith(\"${marker}\"))][0].id // empty")"; then
    warn "could not read the comments of #${number}"
    return 0
  fi
  id="${found%%$'\n'*}"
  if [ -n "$id" ]; then
    url="$(gh api -X PATCH "repos/${GITHUB_REPOSITORY}/issues/comments/${id}" -F "body=@${report}" --jq .html_url)" ||
      { warn "could not rewrite comment ${id} on #${number}"; return 0; }
  else
    url="$(gh api -X POST "repos/${GITHUB_REPOSITORY}/issues/${number}/comments" -F "body=@${report}" --jq .html_url)" ||
      { warn "could not comment on #${number}: give the job pull-requests: write"; return 0; }
  fi
  echo "Report: ${url}"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    echo "comment-url=${url}" >>"$GITHUB_OUTPUT" || warn "could not write the step output"
  fi
  return 0
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main
fi
