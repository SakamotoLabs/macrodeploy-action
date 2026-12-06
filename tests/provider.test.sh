#!/usr/bin/env bash
# Tests for provider.sh: which credentials and model a run ends up with.
# Run: bash tests/provider.test.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
FAILS=0

# Print one variable as provider.sh leaves it, starting from a clean environment.
after() { # after <var> <env assignments...>
  local var="$1"; shift
  env -i PATH="$PATH" "$@" bash -c ". '$HERE/provider.sh' >/dev/null; printf '%s' \"\${$var-<unset>}\""
}
check() { # check <name> <got> <want>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; FAILS=$((FAILS + 1)); fi
}

DI=(INPUT_DEEPINFRA_API_KEY=di-key INPUT_ANTHROPIC_API_KEY=sk-ant INPUT_CLAUDE_CODE_OAUTH_TOKEN=oauth
    ANTHROPIC_API_KEY=sk-ant INPUT_MODEL=claude-sonnet-4-6)

# Happy path: a DeepInfra key sends every call to DeepInfra with that key.
check "base url"            "$(after ANTHROPIC_BASE_URL "${DI[@]}")"   "https://api.deepinfra.com/anthropic"
check "bearer token"        "$(after ANTHROPIC_AUTH_TOKEN "${DI[@]}")" "di-key"
check "no anthropic key"    "$(after ANTHROPIC_API_KEY "${DI[@]}")"    "<unset>"
check "input key blanked"   "$(after INPUT_ANTHROPIC_API_KEY "${DI[@]}")" ""
check "oauth blanked"       "$(after INPUT_CLAUDE_CODE_OAUTH_TOKEN "${DI[@]}")" ""
check "claude id replaced"  "$(after INPUT_MODEL "${DI[@]}")"          "moonshotai/Kimi-K3.1-Pro"
check "deep review model"   "$(after INPUT_REVIEW_DEEP_MODEL "${DI[@]}")" "moonshotai/Kimi-K3.1-Pro"
check "subagent model"      "$(after CLAUDE_CODE_SUBAGENT_MODEL "${DI[@]}")" "moonshotai/Kimi-K3.1-Pro"
check "haiku slot"          "$(after ANTHROPIC_DEFAULT_HAIKU_MODEL "${DI[@]}")" "moonshotai/Kimi-K3.1-Pro"

# Edge: a DeepInfra model id the workflow chose is kept.
check "chosen model kept"   "$(after INPUT_MODEL INPUT_DEEPINFRA_API_KEY=di-key INPUT_MODEL=zai-org/GLM-5.3)" "zai-org/GLM-5.3"
check "chosen model in slot" "$(after ANTHROPIC_DEFAULT_OPUS_MODEL INPUT_DEEPINFRA_API_KEY=di-key INPUT_MODEL=zai-org/GLM-5.3)" "zai-org/GLM-5.3"

# No DeepInfra key: nothing changes.
check "anthropic untouched" "$(after ANTHROPIC_BASE_URL INPUT_ANTHROPIC_API_KEY=sk-ant INPUT_MODEL=claude-sonnet-4-6)" "<unset>"
check "anthropic key kept"  "$(after INPUT_ANTHROPIC_API_KEY INPUT_ANTHROPIC_API_KEY=sk-ant)" "sk-ant"
check "anthropic model kept" "$(after INPUT_MODEL INPUT_ANTHROPIC_API_KEY=sk-ant INPUT_MODEL=claude-sonnet-4-6)" "claude-sonnet-4-6"
check "empty key ignored"   "$(after ANTHROPIC_BASE_URL INPUT_DEEPINFRA_API_KEY= INPUT_ANTHROPIC_API_KEY=sk-ant)" "<unset>"

[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
