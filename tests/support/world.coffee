# ──────────────────────────────────────────────────────────────────────────
# The world a scenario test runs in: a scratch folder, a database in it,
# and the `deps` a story is handed.
#
# A story takes (input, deps). In `way` itself `deps` is the real outside
# world (src/cli.coffee, `liveDeps`). Here it is the same shape with a
# scratch HOME, a fixed clock, and whatever a test swaps in:
#
#   withWorld (world) ->
#     way.setUpDatabase {}, world.deps
#     result = way.listFlows {}, world.deps
#
# References:
#   • fs.mkdtempSync:   https://nodejs.org/api/fs.html#fsmkdtempsyncprefix-options
#   • spawnSync:        https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
os = require 'node:os'
path = require 'node:path'
{ spawnSync } = require 'node:child_process'
sqlite = require '../../src/sqlite'
cli = require '../../src/cli'

REPO = path.resolve __dirname, '..', '..'
WAY = path.join REPO, 'bin', 'way'
SILENT = { log: (->), warn: (->), error: (->) }

# A logger that keeps what it is told, for tests that read it back.
recordingLogger = ->
  lines = []
  keep = (parts...) -> lines.push parts.join ' '
  { lines, log: keep, warn: keep, error: keep }

# The deps for a world whose HOME is `home`. `overrides` replaces any of them.
makeDeps = (home, overrides = {}) ->
  {
    env: { HOME: home, PATH: process.env.PATH }
    cwd: home
    dbPath: undefined
    schemaPath: path.join REPO, 'schema.sql'
    log: SILENT
    now: -> new Date '2026-01-02T03:04:05.678Z'
    run: cli.runCommand
    open: sqlite.openDatabase
    checkSqlite: sqlite.checkSqlite3Available
    overrides...
  }

# Run `body` in a fresh world, then remove it.
#   world.home          the scratch HOME (its real path)
#   world.dbPath        where `way` keeps its database under that HOME
#   world.deps          deps for stories
#   world.depsWith(o)   the same deps with some replaced
#   world.write(f, t)   write a file under HOME; returns its full path
#   world.db()          the database, opened directly, to check what was stored
withWorld = (body) ->
  # realpath: on macOS the temp folder is reached through a symlink.
  home = fs.realpathSync fs.mkdtempSync path.join os.tmpdir(), 'way-test-'
  world =
    home: home
    dbPath: path.join home, '.waystation', 'way.db'
    deps: makeDeps home
    depsWith: (overrides) -> makeDeps home, overrides
    write: (file, text) ->
      full = path.join home, file
      fs.mkdirSync path.dirname(full), { recursive: yes }
      fs.writeFileSync full, text
      full
    db: -> sqlite.openDatabase path.join home, '.waystation', 'way.db'
  try
    body world
  finally
    fs.rmSync home, { recursive: yes, force: yes }

# Run the real `way` program, as a user would. Returns { code, stdout, stderr }.
runWay = (args, options = {}) ->
  result = spawnSync process.execPath, [WAY, args...],
    cwd: options.cwd
    env: { PATH: process.env.PATH, NO_COLOR: '1', (options.env ? {})... }
    encoding: 'utf8'
    input: options.input ? ''
  throw result.error if result.error
  { code: result.status, stdout: result.stdout, stderr: result.stderr }

module.exports = { REPO, WAY, SILENT, recordingLogger, makeDeps, withWorld, runWay }
