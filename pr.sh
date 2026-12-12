#!/usr/bin/env bash
# Opening the implement agent's pull request. Sourced by implement.sh.
#
# GitHub holds the pull_request workflows of a PR opened with the workflow's GITHUB_TOKEN
# (the author is github-actions[bot]) until someone approves them. A PR opened with a
# GitHub App's token runs them normally. The MacroDeploy App opens the agent's PR as soon
# as it sees the agent's branch pushed, so with open_pr=false the action leaves the opening
# to it: it waits for that PR and fills in the body. If no PR comes within the wait, it
# opens one itself, so the work is never stranded on a branch.

PR_WAIT_SECONDS="${PR_WAIT_SECONDS:-120}"
PR_POLL_SECONDS="${PR_POLL_SECONDS:-5}"

_pr_api() {
  curl -s -H "Authorization: Bearer ${GITHUB_TOKEN}" -H "Accept: application/vnd.github+json" "$@"
}

# find_open_pr <branch>: the number of the open PR from that branch, or nothing.
find_open_pr() {
  _pr_api "https://api.github.com/repos/${GITHUB_REPOSITORY}/pulls?state=open&head=${GITHUB_REPOSITORY%%/*}:$1" \
    | jq -r 'if type == "array" then (.[0].number // empty) else empty end' 2>/dev/null
}

# create_pr <branch> <pr json>: open the PR with the workflow token. When GitHub refuses
# because one is already open for the branch, that one is the answer.
create_pr() {
  local resp num
  resp=$(_pr_api -X POST "https://api.github.com/repos/${GITHUB_REPOSITORY}/pulls" -d "$2")
  num=$(printf '%s' "$resp" | jq -r '.number // empty' 2>/dev/null)
  if [ -z "$num" ]; then
    echo "implement: PR create failed: $(printf '%s' "$resp" | jq -r '.message // "unknown"' 2>/dev/null)" >&2
    num=$(find_open_pr "$1")
  fi
  printf '%s' "$num"
}

# agent_pr <branch> <pr json>: print the number of the agent's PR (nothing if there is none).
agent_pr() {
  local branch="$1" json="$2" num waited=0
  if [ "${INPUT_OPEN_PR:-true}" != "false" ]; then
    create_pr "$branch" "$json"
    return
  fi
  while :; do
    num=$(find_open_pr "$branch")
    if [ -n "$num" ]; then
      _pr_api -X PATCH "https://api.github.com/repos/${GITHUB_REPOSITORY}/pulls/${num}" \
        -d "$(printf '%s' "$json" | jq -c '{body}')" >/dev/null
      printf '%s' "$num"
      return
    fi
    [ "$waited" -ge "$PR_WAIT_SECONDS" ] && break
    sleep "$PR_POLL_SECONDS"
    waited=$((waited + PR_POLL_SECONDS))
  done
  echo "implement: the MacroDeploy App opened no PR within ${PR_WAIT_SECONDS}s, opening it with the workflow token" >&2
  create_pr "$branch" "$json"
}
