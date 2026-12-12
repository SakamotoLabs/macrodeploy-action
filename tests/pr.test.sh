#!/usr/bin/env bash
# Tests for pr.sh: who opens the agent's pull request, and which number implement.sh gets back.
# Run: bash tests/pr.test.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
FAILS=0
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

check() { # check <name> <got> <want>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; FAILS=$((FAILS + 1)); fi
}

# run <env assignments...> -- prints the PR number agent_pr returns; every API call lands in $WORK/calls.
# A fake curl stands in for GitHub:
#   APPEARS_AT=N  the open-PR list is empty until the Nth time it is read (0 = never)
#   POST_NUMBER   the number a PR creation returns (empty = GitHub refused it)
run() {
  : >"$WORK/calls"; echo 0 >"$WORK/reads"
  env -i PATH="$PATH" WORK="$WORK" GITHUB_TOKEN=t GITHUB_REPOSITORY=SakamotoLabs/app \
    PR_POLL_SECONDS=1 PR_WAIT_SECONDS=3 "$@" bash -c '
    . "'"$HERE"'/pr.sh"
    sleep() { :; }
    curl() {
      local method=GET url="" data=""
      while [ $# -gt 0 ]; do
        case "$1" in
          -X) method="$2"; shift ;;
          -d) data="$2"; shift ;;
          https://*) url="$1" ;;
        esac
        shift
      done
      echo "$method $url $data" >>"$WORK/calls"
      case "$method" in
        GET)
          local n=$(( $(cat "$WORK/reads") + 1 )); echo "$n" >"$WORK/reads"
          if [ "${APPEARS_AT:-0}" -ne 0 ] && [ "$n" -ge "$APPEARS_AT" ]; then echo "[{\"number\":7}]"; else echo "[]"; fi ;;
        POST)
          if [ -n "${POST_NUMBER:-}" ]; then echo "{\"number\":$POST_NUMBER}"; else echo "{\"message\":\"Validation Failed\"}"; fi ;;
        PATCH) echo "{}" ;;
      esac
    }
    agent_pr "macrodeploy/issue-3" "{\"title\":\"Implement #3\",\"head\":\"macrodeploy/issue-3\",\"base\":\"main\",\"body\":\"the summary\"}"
  ' 2>/dev/null
}
count() { grep -c "^$1 " "$WORK/calls"; }

# Default (open_pr unset or true): the action opens the PR itself with the workflow token, as before.
check "default opens it"            "$(run POST_NUMBER=5)" "5"
check "default posts once"          "$(count POST)" "1"
check "default never waits"         "$(count GET)" "0"
check "true opens it"               "$(run INPUT_OPEN_PR=true POST_NUMBER=5)" "5"

# Edge: GitHub refuses the creation because a PR for the branch already exists: use that one.
check "refused creation finds open" "$(run POST_NUMBER= APPEARS_AT=1)" "7"

# open_pr=false: the MacroDeploy App opens it; the action only waits for it and fills in the body.
check "app PR already there"        "$(run INPUT_OPEN_PR=false APPEARS_AT=1 POST_NUMBER=5)" "7"
check "app PR: no post"             "$(count POST)" "0"
check "app PR: body set"            "$(grep -c '^PATCH .*/pulls/7 .*the summary' "$WORK/calls")" "1"
check "app PR: asks for the branch" "$(grep -c '^GET .*pulls?state=open&head=SakamotoLabs:macrodeploy/issue-3' "$WORK/calls")" "1"
check "app PR arrives later"        "$(run INPUT_OPEN_PR=false APPEARS_AT=3 POST_NUMBER=5)" "7"
check "app PR later: no post"       "$(count POST)" "0"

# Failure: the App never opens it, so the work is not lost: the action opens it after the wait.
check "no app PR falls back"        "$(run INPUT_OPEN_PR=false POST_NUMBER=5)" "5"
check "fallback waited the limit"   "$(count GET)" "4"
check "fallback posted once"        "$(count POST)" "1"
check "nothing anywhere is empty"   "$(run INPUT_OPEN_PR=false POST_NUMBER=)" ""

[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
