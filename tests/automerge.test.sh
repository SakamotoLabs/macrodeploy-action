#!/usr/bin/env bash
# Tests for automerge.sh's risk check: which changed paths still need a human.
# Run: bash tests/automerge.test.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
FAILS=0
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

check() { # check <name> <got> <want>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; FAILS=$((FAILS + 1)); fi
}

EMPTY_SCHEMA='generator client {
  provider = "prisma-client-js"
}

datasource db {
  provider = "postgresql"
  url      = env("DATABASE_URL")
}'
MODEL_SCHEMA="$EMPTY_SCHEMA

model Note {
  id   Int    @id @default(autoincrement())
  body String
}"

# repo <name> <schema on main> [file on main...] -- a clone whose origin/main holds the given files.
repo() {
  local dir="$WORK/$1" schema="$2"; shift 2
  git init -q -b main "$dir"
  git -C "$dir" config user.email t@example.com; git -C "$dir" config user.name t
  mkdir -p "$dir/prisma"; printf '%s\n' "$schema" >"$dir/prisma/schema.prisma"
  echo "app" >"$dir/page.tsx"
  local f; for f in "$@"; do mkdir -p "$dir/$(dirname "$f")"; echo "x" >"$dir/$f"; done
  git -C "$dir" add -A; git -C "$dir" commit -qm base
  git -C "$dir" update-ref refs/remotes/origin/main HEAD
  echo "$dir"
}

# risky <dir> <changed paths, one per line> -- what the risk check flags against origin/main.
risky() {
  (cd "$1" && . "$HERE/automerge.sh" && am_risky_paths main "$2")
}

FIRST_MIGRATION='prisma/schema.prisma
prisma/migrations/20261212000000_init/migration.sql
prisma/migrations/migration_lock.toml
app/notes/page.tsx
tests/notes.test.ts'

# Happy path: the app's first version adds its first migration to an empty database.
new_app=$(repo new "$EMPTY_SCHEMA")
check "first migration on an empty app passes" "$(risky "$new_app" "$FIRST_MIGRATION")" ""

# A migration whose name happens to contain a risky word is still just a first migration.
check "first migration named after tokens passes" \
  "$(risky "$new_app" 'prisma/migrations/20261212000000_auth_tokens/migration.sql')" ""

# The first-version allowance covers migrations only: other risky paths still need a human.
check "first version still flags auth code" \
  "$(risky "$new_app" "$FIRST_MIGRATION
app/auth/login.ts")" "app/auth/login.ts"

# Later changes: main already has a migration, so the database may hold data.
migrated=$(repo migrated "$MODEL_SCHEMA" prisma/migrations/20261201000000_init/migration.sql)
check "later migration needs a human" \
  "$(risky "$migrated" 'prisma/migrations/20261212000000_add_tag/migration.sql')" \
  "prisma/migrations/20261212000000_add_tag/migration.sql"

# Edge: main declares models but has no migrations (schema pushed some other way): the
# database may already hold tables, so this is not a first version.
pushed=$(repo pushed "$MODEL_SCHEMA")
check "models without migrations need a human" \
  "$(risky "$pushed" 'prisma/migrations/20261212000000_init/migration.sql')" \
  "prisma/migrations/20261212000000_init/migration.sql"

# Failure: the base branch can't be read, so nothing proves the database is empty.
no_base=$(repo nobase "$EMPTY_SCHEMA")
git -C "$no_base" update-ref -d refs/remotes/origin/main
check "unknown base needs a human" \
  "$(risky "$no_base" 'prisma/migrations/20261212000000_init/migration.sql')" \
  "prisma/migrations/20261212000000_init/migration.sql"

# Edge: a large schema whose model comes first, checked under the callers' pipefail.
BIG_SCHEMA="$MODEL_SCHEMA
$(for i in $(seq 1 4000); do echo "// padding line $i to outgrow a pipe buffer"; done)"
big=$(repo big "$EMPTY_SCHEMA")
printf 'model First {\n  id Int @id\n}\n%s\n' "$BIG_SCHEMA" >"$big/prisma/schema.prisma"
git -C "$big" commit -qam big; git -C "$big" update-ref refs/remotes/origin/main HEAD
check "large schema with models needs a human" \
  "$(cd "$big" && set -o pipefail && . "$HERE/automerge.sh" && am_risky_paths main 'prisma/migrations/1_init/migration.sql')" \
  "prisma/migrations/1_init/migration.sql"

# Non-Prisma migrations are untouched by the allowance.
check "alembic migration needs a human" \
  "$(risky "$new_app" 'alembic/versions/0001_init.py')" "alembic/versions/0001_init.py"

# Unchanged behaviour for ordinary diffs.
check "low-risk diff passes" "$(risky "$new_app" 'app/page.tsx
tests/page.test.ts')" ""

[ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }
