# Action image: carries the verify engine + review script + the runtimes needed
# to install deps and run checks for Node and Python repos. The consumer's repo
# is mounted at $GITHUB_WORKSPACE; nothing is installed into their repo.
# Pull the base via Google's Docker Hub mirror — Docker Hub's anonymous pulls are
# rate-limited and time out intermittently on shared CI runners, which fails the
# action build. mirror.gcr.io is a reliable pull-through cache with no such limit.
FROM mirror.gcr.io/library/node:20-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash git jq curl ca-certificates python3 python3-pip python3-venv \
    && rm -rf /var/lib/apt/lists/*

# Claude Code CLI powers the Issue→PR agent (implement mode).
RUN npm install -g @anthropic-ai/claude-code

# QA mode drives a headless Chrome through the running app via the Playwright MCP
# server (and can run the repo's own Playwright/Cypress E2E). Install a real
# Chromium from Debian and point the MCP at it via --executable-path, so we don't
# depend on Playwright's separately-managed chrome-for-testing download at runtime.
RUN apt-get update && apt-get install -y --no-install-recommends chromium \
    && npm install -g @playwright/mcp@latest playwright@latest \
    && rm -rf /var/lib/apt/lists/*
ENV PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH=/usr/bin/chromium

COPY verify.sh /usr/local/bin/verify.sh
COPY autofix.sh /usr/local/bin/autofix.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY provider.sh /usr/local/bin/provider.sh
COPY implement.sh /usr/local/bin/implement.sh
COPY fix.sh /usr/local/bin/fix.sh
COPY resolve.sh /usr/local/bin/resolve.sh
COPY steer.sh /usr/local/bin/steer.sh
COPY repo-context.sh /usr/local/bin/repo-context.sh
COPY scoped-tests.sh /usr/local/bin/scoped-tests.sh
COPY review.mjs /usr/local/bin/review.mjs
COPY review-pr.sh /usr/local/bin/review-pr.sh
COPY security.mjs /usr/local/bin/security.mjs
COPY coverage.mjs /usr/local/bin/coverage.mjs
COPY deploy-audit.mjs /usr/local/bin/deploy-audit.mjs
COPY deploy-setup.sh /usr/local/bin/deploy-setup.sh
COPY recommend.mjs /usr/local/bin/recommend.mjs
COPY research.mjs /usr/local/bin/research.mjs
COPY checklist.mjs /usr/local/bin/checklist.mjs
COPY automerge.sh /usr/local/bin/automerge.sh
COPY pr.sh /usr/local/bin/pr.sh
COPY plan.mjs /usr/local/bin/plan.mjs
COPY qa.mjs /usr/local/bin/qa.mjs
# Audit/review rubrics are NOT bundled here — they're proprietary and provided at
# runtime by the MacroDeploy dashboard via the `skill` input. Runs without a
# passed skill fall back to a generic review.
RUN chmod +x /usr/local/bin/verify.sh /usr/local/bin/autofix.sh /usr/local/bin/entrypoint.sh /usr/local/bin/implement.sh /usr/local/bin/fix.sh /usr/local/bin/review-pr.sh /usr/local/bin/resolve.sh /usr/local/bin/steer.sh /usr/local/bin/repo-context.sh /usr/local/bin/deploy-setup.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
