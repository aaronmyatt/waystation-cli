# ──────────────────────────────────────────────────────────────────────────
# The scripted session the golden harness runs (tests/support/golden.coffee).
#
# Each step is one `way` command:
#   name      its label in the transcript
#   args      the command line. `$ROOT` is the sandbox; `$FLOW1`… are flow ids
#             an earlier step captured; `$ID_<NAME>` is a saved flow's id.
#   capture   keep the flow id this step prints, under this name
#   env       extra environment (GOLDEN_GLOW=fail makes the glow stand-in fail)
#   cwd       where to run it; the made-up repository unless said
#   file      a file the step writes, whose contents join the transcript
#   sorted    compare the output with its lines sorted (see runSteps)
#   loose     the message comes from the runtime or from sqlite3, so only the
#             exit status and this pattern are compared, not the exact words
# ──────────────────────────────────────────────────────────────────────────

LONG_NOTE = 'why: the server only starts listening once every handler above is in place, so this is last'

# Against a fresh database. Ids and times vary; the transcript is normalised.
WRITE = [
  { name: 'version', args: ['--version'] }
  { name: 'version-short', args: ['-V'] }
  { name: 'help', args: ['--help'] }
  { name: 'no-arguments', args: [] }
  { name: 'unknown-command', args: ['bogus'] }
  { name: 'sync', args: ['sync'], loose: /^sync is not yet implemented\./ }
  { name: 'list-before-init', args: ['list'], loose: /^Error: / }
  { name: 'init', args: ['init'] }
  { name: 'init-again', args: ['init'] }
  { name: 'init-verbose', args: ['init', '-v'] }
  { name: 'init-other-db', args: ['init', '--db', '$ROOT/alt/way.db'] }
  { name: 'list-empty', args: ['list'] }
  { name: 'list-empty-plain', args: ['list', '--plain'] }
  { name: 'list-empty-json', args: ['list', '--json'] }
  { name: 'add-no-spec', args: ['add'] }
  { name: 'add-no-colon', args: ['add', 'nocolon'] }
  { name: 'add-line-zero', args: ['add', 'src/server.ts:0'] }
  { name: 'add-line-not-a-number', args: ['add', 'src/server.ts:abc'] }
  { name: 'add-range-backwards', args: ['add', 'src/server.ts:5:2'] }
  { name: 'add-line-past-end', args: ['add', 'src/server.ts:999'] }
  { name: 'add-range-past-end', args: ['add', 'src/server.ts:5:999'] }
  { name: 'add-missing-file', args: ['add', 'missing.ts:1'], loose: /^Error: / }
  { name: 'add-first', args: ['add', 'src/server.ts:5'], capture: 'FLOW1' }
  { name: 'add-top-of-file', args: ['add', 'src/server.ts:1', '--flow', '$FLOW1'] }
  {
    name: 'add-end-of-file-with-note'
    args: ['add', 'src/server.ts:12', '--flow', '$FLOW1', '--title', 'Last line', '--desc', LONG_NOTE]
  }
  { name: 'add-range', args: ['add', 'lib/tool.py:2:4', '--flow', '$FLOW1', '--title', 'A range'] }
  { name: 'add-same-line-again', args: ['add', 'src/server.ts:5', '--flow', '$FLOW1'] }
  { name: 'add-local-only', args: ['add', 'notes/crlf.txt:2', '--local-only'], capture: 'FLOW2' }
  {
    name: 'add-outside-any-repo'
    args: ['add', '$ROOT/work/loose/outside.rb:1', '--title', "It's quoted?", '--desc', "has 'quotes' and a ? mark"]
    capture: 'FLOW3'
  }
  { name: 'add-desc-only', args: ['add', 'src/server.ts:8', '--flow', '$FLOW3', '--desc', 'A short note.'] }
  { name: 'add-to-unknown-flow', args: ['add', 'src/server.ts:9', '--flow', 'not-a-flow'] }
  { name: 'rename', args: ['rename', '$FLOW1', 'server-start-up'] }
  { name: 'rename-several-words', args: ['rename', '$FLOW2', 'line', 'endings', 'on', 'windows'] }
  { name: 'rename-by-name', args: ['rename', 'server-start-up', 'x'] }
  { name: 'rename-unknown-id', args: ['rename', 'nope', 'x'] }
  { name: 'rename-no-id', args: ['rename'] }
  { name: 'rename-no-name', args: ['rename', '$FLOW1'] }
  { name: 'list-after', args: ['list'], sorted: yes }
  { name: 'list-after-plain', args: ['list', '--plain'], sorted: yes }
  { name: 'list-after-json', args: ['list', '--json'], sorted: yes }
  { name: 'show-after-json', args: ['show', '$FLOW1', '--json'] }
  { name: 'show-after-raw', args: ['show', '$FLOW3', '--raw'] }
]

GLOW_FAILS = { GOLDEN_GLOW: 'fail' }
BOTH_FAIL = { GOLDEN_GLOW: 'fail', GOLDEN_BAT: 'fail' }

# Against the database rebuilt from session.json. Nothing varies.
READ = [
  { name: 'list', args: ['list'] }
  { name: 'list-plain', args: ['list', '--plain'] }
  { name: 'list-json', args: ['list', '--json'] }
  { name: 'list-json-and-plain', args: ['list', '--json', '--plain'] }

  { name: 'show-by-id', args: ['show', '$ID_SERVER_START_UP'] }
  { name: 'show-by-part-of-name', args: ['show', 'start-up'] }
  { name: 'show-newest-of-two', args: ['show', 'twin', '--raw'] }
  { name: 'show-archived', args: ['show', 'server-archived'] }
  { name: 'show-no-match', args: ['show', 'nope'] }
  { name: 'show-no-flow-named', args: ['show'] }
  { name: 'show-json', args: ['show', '$ID_SERVER_START_UP', '--json'] }
  { name: 'show-raw', args: ['show', '$ID_SERVER_START_UP', '--raw'] }
  { name: 'show-json-and-raw', args: ['show', '$ID_SERVER_START_UP', '--json', '--raw'] }
  { name: 'show-with-bat', args: ['show', '$ID_SERVER_START_UP'], env: GLOW_FAILS }
  { name: 'show-built-in', args: ['show', '$ID_SERVER_START_UP'], env: BOTH_FAIL }
  { name: 'show-old-formats', args: ['show', 'old formats'] }
  { name: 'show-old-formats-json', args: ['show', 'old formats', '--json'] }
  { name: 'show-old-formats-raw', args: ['show', 'old formats', '--raw'] }
  { name: 'show-old-formats-built-in', args: ['show', 'old formats'], env: BOTH_FAIL }
  { name: 'show-empty', args: ['show', 'empty flow'] }
  { name: 'show-empty-raw', args: ['show', 'empty flow', '--raw'] }
  { name: 'show-outside-repo', args: ['show', '$ID_NEW_FLOW_2026_01_01T00_00_03_000Z', '--raw'] }

  { name: 'export-by-id', args: ['export', '$ID_SERVER_START_UP'] }
  { name: 'export-by-part-of-name', args: ['export', 'start-up'] }
  { name: 'export-newest-of-two', args: ['export', 'twin'] }
  { name: 'export-no-match', args: ['export', 'nope'] }
  { name: 'export-no-flow-named', args: ['export'] }
  { name: 'export-no-links', args: ['export', '$ID_SERVER_START_UP', '--no-export-links'] }
  { name: 'export-frontmatter', args: ['export', '$ID_SERVER_START_UP', '--frontmatter'] }
  { name: 'export-out', args: ['export', '$ID_SERVER_START_UP', '--out', '$ROOT/out/flow.md'], file: '$ROOT/out/flow.md' }
  { name: 'export-pretty', args: ['export', '$ID_SERVER_START_UP', '--pretty'] }
  { name: 'export-pretty-built-in', args: ['export', '$ID_SERVER_START_UP', '--pretty'], env: BOTH_FAIL }
  { name: 'export-pretty-and-out', args: ['export', '$ID_SERVER_START_UP', '--pretty', '--out', '$ROOT/out/no.md'] }
  { name: 'export-json', args: ['export', '$ID_SERVER_START_UP', '--json'] }
  { name: 'export-json-out', args: ['export', '$ID_SERVER_START_UP', '--json', '--out', '$ROOT/out/flow.json'], file: '$ROOT/out/flow.json' }
  { name: 'export-json-and-frontmatter', args: ['export', '$ID_SERVER_START_UP', '--json', '--frontmatter'] }
  { name: 'export-json-and-pretty', args: ['export', '$ID_SERVER_START_UP', '--json', '--pretty'] }
  { name: 'export-json-and-no-links', args: ['export', '$ID_SERVER_START_UP', '--json', '--no-export-links'] }
  { name: 'export-empty', args: ['export', 'empty flow'] }
  { name: 'export-empty-json', args: ['export', 'empty flow', '--json'] }
  { name: 'export-old-formats', args: ['export', 'old formats'] }
  { name: 'export-old-formats-no-links', args: ['export', 'old formats', '--no-export-links'] }
  { name: 'export-old-formats-frontmatter', args: ['export', 'old formats', '--frontmatter'] }
  { name: 'export-old-formats-json', args: ['export', 'old formats', '--json'] }
  { name: 'export-line-endings', args: ['export', 'line endings'] }
  { name: 'export-line-endings-json', args: ['export', 'line endings', '--json'] }
  { name: 'export-outside-repo', args: ['export', '$ID_NEW_FLOW_2026_01_01T00_00_03_000Z'] }
  { name: 'export-outside-repo-no-links', args: ['export', '$ID_NEW_FLOW_2026_01_01T00_00_03_000Z', '--no-export-links'] }
  { name: 'export-outside-repo-json', args: ['export', '$ID_NEW_FLOW_2026_01_01T00_00_03_000Z', '--json'] }
]

module.exports = { WRITE, READ }
