#!/usr/bin/env bash
# Record the golden session from the Deno build of `way`.
#
# Run once, before the TypeScript goes. It records twice and compares, to
# prove nothing in the recording depends on when it was made, then checks
# the Deno build against what it just wrote. This script is deleted at the
# cutover: after that there is no Deno build to record from.
#
#   scripts/record-goldens.sh
#
# Ref: https://docs.deno.com/runtime/reference/cli/run/
# Ref: https://docs.deno.com/runtime/reference/env_variables/#special-environment-variables (DENO_DIR)
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo"

# The sandbox gives `way` its own HOME, so point Deno at the real module cache.
DENO_DIR="$(deno info --json | node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(0,"utf8")).denoDir)')"
export DENO_DIR
export WAY_CMD="deno run --allow-read --allow-write --allow-env --allow-run --config $repo/deno.json $repo/src/cli.ts"

record() { GOLDEN_RECORD=1 node --require coffeescript/register tests/golden.test.coffee; }

record
first="$(mktemp -d)"
cp tests/golden/write.txt tests/golden/read.txt tests/golden/session.json "$first/"

record
for file in write.txt read.txt session.json; do
  diff -u "$first/$file" "tests/golden/$file" || { echo "Recording $file twice gave two answers." >&2; exit 1; }
done
rm -r "$first"
echo "Two recordings agree."

# The harness must pass the build it was recorded from.
node --require coffeescript/register tests/golden.test.coffee
