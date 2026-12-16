#!/usr/bin/env bash
#
# comment_test.sh — run comment.sh against a fake gh that records its calls,
# and check what it posts, rewrites or leaves alone.
#
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# The fake gh answers from files under $work/gh and logs each call.
mkdir -p "$work/bin" "$work/gh"
cat >"$work/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$FAKE_GH/calls"
case "$*" in
  *"pulls/7 "*) cat "$FAKE_GH/head" ;;
  *"issues/7/comments --jq"*) cat "$FAKE_GH/found" ;;
  "api -X PATCH"*) [ -f "$FAKE_GH/fail" ] && exit 1; echo "https://github.com/o/r/pull/7#issuecomment-5" ;;
  "api -X POST"*) [ -f "$FAKE_GH/fail" ] && exit 1; echo "https://github.com/o/r/pull/7#issuecomment-9" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$work/bin/gh"

failures=0

# run_case writes the event and the fake's answers, runs comment.sh and
# checks that it exits 0 and that its output and calls contain want.
run_case() {
  local name="$1" event="$2" head="$3" found="$4" want="$5" fail="${6:-}"
  rm -f "$work/gh/"* "$work/outputs"
  printf '%s' "$event" >"$work/event.json"
  printf '%s\n' "$head" >"$work/gh/head"
  printf '%s' "$found" >"$work/gh/found"
  [ -n "$fail" ] && touch "$work/gh/fail"
  local out status
  set +e
  out="$(cd "$work" && PATH="$work/bin:$PATH" FAKE_GH="$work/gh" GITHUB_EVENT_PATH="$work/event.json" \
    GITHUB_REPOSITORY=o/r GITHUB_OUTPUT="$work/outputs" INPUT_REPORT="${REPORT:-report.md}" \
    bash "$here/comment.sh" 2>&1
    status=$?
    cat "$work/gh/calls" "$work/outputs" 2>/dev/null
    exit "$status")"
  status=$?
  set -e
  if [ "$status" -ne 0 ] || [[ "$out" != *"$want"* ]]; then
    printf 'FAIL: %s (exit %d), want %q in:\n%s\n' "$name" "$status" "$want" "$out"
    failures=$((failures + 1))
  else
    printf 'ok:   %s\n' "$name"
  fi
}

printf '<!-- gomagi -->\n## Mutation testing\n\nNone of 3 mutants lived (score 100.0%%).\n' >"$work/report.md"
pr='{"pull_request":{"number":7,"head":{"sha":"abc","repo":{"full_name":"o/r"}}}}'

run_case "a first run posts" "$pr" abc "" "api -X POST repos/o/r/issues/7/comments -F body=@report.md --jq .html_url"
run_case "the step outputs the URL" "$pr" abc "" "comment-url=https://github.com/o/r/pull/7#issuecomment-9"
run_case "a later run rewrites" "$pr" abc $'5\n' "api -X PATCH repos/o/r/issues/comments/5 -F body=@report.md"
run_case "an older commit leaves the comment" "$pr" def "" "The head of #7 moved from abc to def"
run_case "a fork only has the summary" '{"pull_request":{"number":7,"head":{"sha":"abc","repo":{"full_name":"x/r"}}}}' abc "" "A pull request from x/r"
run_case "a push has no pull request" '{"ref":"refs/heads/main"}' abc "" "Not a pull request"
run_case "a failed post warns" "$pr" abc "" "::warning title=gomagi comment::could not comment on #7" fail
REPORT=missing.md run_case "a missing report warns" "$pr" abc "" "no report at missing.md"
printf 'not a report\n' >"$work/other.md"
REPORT=other.md run_case "another file is not posted" "$pr" abc "" "other.md is not a Markdown report of gomagi"

if [ "$failures" -gt 0 ]; then
  echo "${failures} case(s) failed"
  exit 1
fi
