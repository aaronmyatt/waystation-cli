# ──────────────────────────────────────────────────────────────────────────
# The golden harness: one scripted session of `way`, run in a sealed sandbox.
#
# It was first recorded from the Deno build this code was ported from, so
# "the port changed no behaviour" is a file comparison, not a claim. Any
# program that answers to `way` can be put through it:
#
#   npm run golden                             check bin/way
#   WAY_CMD="some other way" npm run golden    check another build
#   GOLDEN_RECORD=1 npm run golden             record instead of check
#
# Record again only after changing what `way` prints or stores on purpose,
# and read the diff of tests/golden/ before committing it: that diff is the
# change in behaviour.
#
# The session has two halves:
#
#   write   init, add, rename… against a fresh database. Ids and times
#           differ on every run, so the transcript is normalised before it
#           is compared. Afterwards the whole database is saved, normalised,
#           as tests/golden/session.json.
#   read    list, show, export… against a database rebuilt from the saved
#           session.json. Nothing varies, so nothing is normalised but the
#           sandbox's own path.
#
# The sandbox has its own HOME, a fixed time zone, no colour, a made-up git
# repository with fixed dates, and stand-ins for `gh`, `glow` and `bat` at
# the front of PATH, so no step touches the network or the real database.
#
# References:
#   • child_process.spawnSync:  https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
#   • fs.mkdtempSync:           https://nodejs.org/api/fs.html#fsmkdtempsyncprefix-options
#   • sqlite3 -json:            https://sqlite.org/cli.html#changing_output_formats
#   • git environment:          https://git-scm.com/book/en/v2/Git-Internals-Environment-Variables
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
os = require 'node:os'
path = require 'node:path'
{ spawnSync } = require 'node:child_process'

REPO = path.resolve __dirname, '..', '..'
GOLDEN = path.join REPO, 'tests', 'golden'
TABLES = ['flows', 'matches', 'flow_matches', 'step_contents']

# Quote one word for a POSIX shell.
shellQuote = (word) -> "'#{String(word).replace /'/g, "'\\''"}'"

# The program under test. A shell string, so it may be several words.
wayCommand = -> process.env.WAY_CMD or "node #{shellQuote path.join REPO, 'bin', 'way'}"

# ── The sandbox ──────────────────────────────────────────────────────────

FIXTURE_FILES =
  'src/server.ts': '''
    import { createServer } from 'node:http';

    const PORT = 8080;

    export function handle(req: Request): Response {
      const url = new URL(req.url);
      const isHealth = url.pathname === '/health' ? true : false;
      if (isHealth) return new Response("it's alive");
      return new Response('not found', { status: 404 });
    }

    createServer(handle).listen(PORT);

  '''
  'lib/tool.py': '''
    # -*- coding: utf-8 -*-
    def greet(name):
        """Say héllo — with an em dash."""
        return f"héllo, {name}"


    print(greet("wörld"))

  '''
  'notes/crlf.txt': 'first\r\nsecond\r\nthird\r\n'

# A stand-in program. `GOLDEN_GLOW=fail` (or `GOLDEN_BAT`) makes it fail the
# way a broken or missing renderer would, so each fallback can be reached.
rendererStub = (name) -> """
  #!/bin/sh
  if [ "$GOLDEN_#{name.toUpperCase()}" = fail ]; then exit 1; fi
  echo "[#{name} $*]"
  cat

"""

run = (command, args, options = {}) ->
  result = spawnSync command, args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, options... }
  throw result.error if result.error
  if result.status isnt 0 and not options.mayFail
    throw new Error "#{command} #{args.join ' '} failed (#{result.status}): #{result.stderr}"
  result

# Build the sandbox: folders, stand-in programs, the made-up repository.
makeSandbox = ->
  # realpath: on macOS the temp folder is reached through a symlink, and git
  # reports the real path. https://nodejs.org/api/fs.html#fsrealpathsyncpath-options
  root = fs.realpathSync fs.mkdtempSync path.join os.tmpdir(), 'way-golden-'
  dirs = {}
  for name in ['home', 'bin', 'work', 'alt', 'out', 'read']
    dirs[name] = path.join root, name
    fs.mkdirSync dirs[name]
  stubs = { gh: '#!/bin/sh\nexit 1\n', glow: rendererStub('glow'), bat: rendererStub('bat') }
  for name, script of stubs
    fs.writeFileSync path.join(dirs.bin, name), script, { mode: 0o755 }
  env =
    PATH: "#{dirs.bin}:#{process.env.PATH}"
    HOME: dirs.home
    TZ: 'UTC'
    NO_COLOR: '1'
    GIT_CONFIG_GLOBAL: '/dev/null'
    GIT_CONFIG_NOSYSTEM: '1'
    GIT_AUTHOR_NAME: 'Golden'
    GIT_AUTHOR_EMAIL: 'golden@example.com'
    GIT_AUTHOR_DATE: '2026-01-01T00:00:00Z'
    GIT_COMMITTER_NAME: 'Golden'
    GIT_COMMITTER_EMAIL: 'golden@example.com'
    GIT_COMMITTER_DATE: '2026-01-01T00:00:00Z'
  # Deno keeps its module cache under HOME unless told otherwise; without
  # this the recorded build would download its dependencies again.
  env.DENO_DIR = process.env.DENO_DIR if process.env.DENO_DIR
  demo = path.join dirs.work, 'demo'
  for file, text of FIXTURE_FILES
    fs.mkdirSync path.dirname(path.join demo, file), { recursive: yes }
    fs.writeFileSync path.join(demo, file), text
  run 'git', ['init', '-q', '-b', 'main'], { cwd: demo, env }
  run 'git', ['add', '.'], { cwd: demo, env }
  run 'git', ['commit', '-q', '-m', 'Fixture'], { cwd: demo, env }
  run 'git', ['remote', 'add', 'origin', 'git@github.com:acme/demo.git'], { cwd: demo, env }
  fs.mkdirSync path.join dirs.work, 'loose'
  fs.writeFileSync path.join(dirs.work, 'loose', 'outside.rb'), "puts 'outside any repo'\n"
  { root, dirs, demo, env, vars: { ROOT: root } }

removeSandbox = (sandbox) -> fs.rmSync sandbox.root, { recursive: yes, force: yes }

# ── Normalising ──────────────────────────────────────────────────────────

UUID = /\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/g
HASH = /\b[0-9a-f]{32}\b/g
SHA = /\b[0-9a-f]{40}\b/g

# A normaliser swaps what differs between runs for something stable. Ids are
# numbered in the order they first appear, and keep their shape, so text
# that is cut out of the output by shape still fits.
makeNormaliser = (sandbox) ->
  uuids = new Map
  hashes = new Map
  numberOf = (seen, found, width) ->
    seen.set found, seen.size + 1 unless seen.has found
    String(seen.get found).padStart width, '0'
  fakeUuid = (found) -> "00000000-0000-4000-8000-#{numberOf uuids, found, 12}"
  fakeHash = (found) -> numberOf hashes, found, 32
  fakeSha = 'c0ffee'.padEnd 40, '0'
  ids = (text) ->
    text
      .replaceAll sandbox.root, '/golden'
      .replaceAll REPO, '<repo>'
      .replace SHA, fakeSha
      .replace UUID, fakeUuid
      .replace HASH, fakeHash
  times = (text) ->
    text
      .replace /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z/g, '<iso>'
      .replace /\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/g, '<time>'
      .replace /-backup-\d+/g, '-backup-<ms>'
  { ids, times, all: (text) -> times ids text }

# ── Running `way` ────────────────────────────────────────────────────────

# `$NAME` in an argument is filled in from the sandbox's variables: `$ROOT`,
# and whatever earlier steps captured.
fill = (text, vars) -> text.replace /\$([A-Z0-9_]+)/g, (whole, name) -> vars[name] ? whole

# Run one step. Returns the raw result; nothing is normalised here.
runStep = (step, sandbox, extraArgs = []) ->
  args = (fill arg, sandbox.vars for arg in [step.args..., extraArgs...])
  result = spawnSync '/bin/sh', ['-c', "#{wayCommand()} \"$@\"", 'way', args...],
    cwd: if step.cwd then fill step.cwd, sandbox.vars else sandbox.demo
    env: { sandbox.env..., (step.env ? {})... }
    encoding: 'utf8'
    input: ''
    maxBuffer: 64 * 1024 * 1024
  throw result.error if result.error
  out = { code: result.status, stdout: result.stdout, stderr: result.stderr }
  if step.capture
    found = /flow ([0-9a-f-]{36})/.exec result.stdout
    sandbox.vars[step.capture] = found[1] if found
  if step.file
    file = fill step.file, sandbox.vars
    out.file = if fs.existsSync file then fs.readFileSync file, 'utf8' else '(no file written)'
  out

# ── The database, saved and rebuilt ──────────────────────────────────────

sqlite = (db, sql, options = {}) ->
  run 'sqlite3', [(if options.json then ['-json'] else [])..., db], { input: sql }

# Every row of the four tables `way` writes, in the order they were made.
readRows = (db) ->
  rows = {}
  for table in TABLES
    { stdout } = sqlite db, "SELECT * FROM #{table} ORDER BY rowid;", { json: yes }
    rows[table] = if stdout.trim() then JSON.parse stdout else []
  rows

sqlValue = (value) ->
  switch
    when not value? then 'NULL'
    when typeof value is 'number' then String value
    else "'#{String(value).replace /'/g, "''"}'"

# Rebuild a database from saved rows: the schema, then one INSERT per row.
# Plain INSERTs rather than `sqlite3 .dump` output, because what `.dump`
# writes changes between sqlite3 versions.
restoreRows = (db, rows) ->
  sqlite db, fs.readFileSync path.join(REPO, 'schema.sql'), 'utf8'
  statements = ['BEGIN;']
  for table in TABLES
    for row in rows[table]
      columns = Object.keys row
      values = (sqlValue row[column] for column in columns)
      statements.push "INSERT INTO #{table} (#{columns.join ', '}) VALUES (#{values.join ', '});"
  statements.push 'COMMIT;'
  sqlite db, statements.join '\n'

# ── The two halves ───────────────────────────────────────────────────────

echo = (step) -> "$ way #{step.args.join ' '}"

# Run steps in order against the sandbox's own database. Returns each
# step's raw result and its normalised one.
runSteps = (sandbox, steps) ->
  normalise = makeNormaliser sandbox
  for step in steps
    raw = runStep step, sandbox
    stdout = normalise.all raw.stdout
    # Rows made in the same second have no settled order, so a step that
    # lists them is compared with its lines sorted.
    stdout = stdout.split('\n').sort().join '\n' if step.sorted
    { name: step.name, echo: echo(step), raw, code: raw.code, stdout, stderr: normalise.all raw.stderr }

# Run the write session. Returns the steps' results, and the database's rows
# after tests/golden/extra.sql has been applied.
runWrite = (sandbox, steps) ->
  results = runSteps sandbox, steps
  db = path.join sandbox.dirs.home, '.waystation', 'way.db'
  # Kept for the contract checks, which need the rows exactly as written.
  rawRows = readRows db
  sqlite db, fs.readFileSync path.join(GOLDEN, 'extra.sql'), 'utf8'
  rows = JSON.parse makeNormaliser(sandbox).ids JSON.stringify readRows db
  { results, rows, rawRows }

# Run the read session against a database rebuilt from `rows`.
runRead = (sandbox, steps, rows) ->
  db = path.join sandbox.dirs.read, 'way.db'
  restoreRows db, rows
  for flow in rows.flows
    sandbox.vars["ID_#{flow.name.toUpperCase().replace /[^A-Z0-9]+/g, '_'}"] = flow.id
  for step in steps
    raw = runStep { step..., cwd: step.cwd ? '$ROOT' }, sandbox, ['--db', db]
    clean = (text) -> text?.replaceAll(sandbox.root, '/golden').replaceAll REPO, '<repo>'
    { name: step.name, echo: echo(step), raw, code: raw.code, stdout: clean(raw.stdout), stderr: clean(raw.stderr), file: clean(raw.file) }

# ── Transcripts on disk ──────────────────────────────────────────────────

# One text file per half: easy to read, easy to diff.
formatTranscript = (results) ->
  parts = for result in results
    lines = ["### step: #{result.name}", result.echo, "exit: #{result.code}", '### stdout', result.stdout, '### stderr', result.stderr]
    lines.push '### file', result.file if result.file?
    lines.join '\n'
  parts.join('\n') + '\n'

parseTranscript = (text) ->
  steps = {}
  for chunk in text.split(/^### step: /m)[1..]
    # Each chunk ends with the newline that separates it from the next one.
    [head, rest] = chunk.replace(/\n$/, '').split /\n### stdout\n/
    [name, echoLine, exitLine] = head.split '\n'
    [stdout, afterStdout] = rest.split /\n### stderr\n/
    [stderr, file] = afterStdout.split /\n### file\n/
    steps[name] = { echo: echoLine, code: Number(exitLine.replace 'exit: ', ''), stdout, stderr, file }
  steps

module.exports = {
  REPO, GOLDEN, TABLES
  makeSandbox, removeSandbox, makeNormaliser
  runStep, runSteps, runWrite, runRead, readRows, restoreRows
  formatTranscript, parseTranscript, wayCommand
}
