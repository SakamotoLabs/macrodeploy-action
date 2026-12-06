#!/usr/bin/env bash
# Sourced by entrypoint.sh before anything calls the model. With a DeepInfra key,
# every Claude Code call in this run goes to DeepInfra's Anthropic-compatible API
# instead of Anthropic, so the same agent and tools run on an open model.

DEEPINFRA_BASE_URL="https://api.deepinfra.com/anthropic"
DEEPINFRA_DEFAULT_MODEL="moonshotai/Kimi-K3.1-Pro"

if [ -n "${INPUT_DEEPINFRA_API_KEY:-}" ]; then
  # DeepInfra ids are "org/name". A bare id is a Claude name (the action's default
  # or a dashboard setting) that DeepInfra does not serve under that name.
  case "${INPUT_MODEL:-}" in
    */*) ;;
    *) export INPUT_MODEL="$DEEPINFRA_DEFAULT_MODEL" ;;
  esac
  # A large diff's review escalates to a second model; keep it on the same provider.
  export INPUT_REVIEW_DEEP_MODEL="$INPUT_MODEL"

  export ANTHROPIC_BASE_URL="$DEEPINFRA_BASE_URL"
  export ANTHROPIC_AUTH_TOKEN="$INPUT_DEEPINFRA_API_KEY"
  # Claude Code names a Claude model for background work and subagents unless told otherwise.
  export ANTHROPIC_DEFAULT_HAIKU_MODEL="$INPUT_MODEL"
  export ANTHROPIC_DEFAULT_SONNET_MODEL="$INPUT_MODEL"
  export ANTHROPIC_DEFAULT_OPUS_MODEL="$INPUT_MODEL"
  export CLAUDE_CODE_SUBAGENT_MODEL="$INPUT_MODEL"
  # Anthropic-only request fields that DeepInfra's API does not take.
  export CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1

  # A session never carries the other provider's credentials: either one, if set,
  # takes precedence over the bearer token inside the CLI.
  unset ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN
  export INPUT_ANTHROPIC_API_KEY="" INPUT_CLAUDE_CODE_OAUTH_TOKEN=""
  echo "provider: DeepInfra, model ${INPUT_MODEL}"
fi
