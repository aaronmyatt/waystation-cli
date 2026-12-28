# ──────────────────────────────────────────────────────────────────────────
# SQLite, through the `sqlite3` program.
#
# This is the one file that knows how the database is reached. It lives
# apart from the big file because it is a third-party integration, not a
# story (see the big file's header).
#
# Why a program and not a library binding:
#   • The VS Code extension and the backend read the same database file.
#     The extension drives `sqlite3` the same way, one process per statement.
#   • Nothing to compile on install.
#
# How one statement runs:
#   1. `?` placeholders are swapped for quoted values (`sqlite3` has no way
#      to pass parameters).
#   2. `sqlite3 -json <database>` is started with the SQL on its stdin.
#   3. Its stdout is a JSON array of rows.
#   4. If the database was busy, wait and try again, up to three times.
#
# Everything here is synchronous: a statement is a child process that is
# waited for. `openDatabase` returns plain functions that close over the
# path, so there is no state in this file.
#
# References:
#   • sqlite3 program:         https://sqlite.org/cli.html
#   • -json output:            https://sqlite.org/cli.html#changing_output_formats
#   • WAL journal mode:        https://sqlite.org/wal.html
#   • PRAGMA busy_timeout:     https://sqlite.org/pragma.html#pragma_busy_timeout
#   • spawnSync:               https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
#   • Atomics.wait (sleep):    https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Atomics/wait
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
{ spawnSync } = require 'node:child_process'

# The most output one statement may produce. 10 MiB.
MAX_BUFFER_BYTES = 10 * 1024 * 1024
# How many times a statement is tried when the database is busy.
MAX_ATTEMPTS = 3

SILENT = { log: (->), warn: (->), error: (->) }

# ── Binding ──────────────────────────────────────────────────────────────

# One value as SQL text. Numbers and NULL go in bare, true and false as 1
# and 0, and anything else as a string with each `'` doubled.
sqlLiteral = (value) ->
  switch
    when not value? then 'NULL'
    when typeof value is 'number' then value.toString()
    when typeof value is 'boolean' then (if value then '1' else '0')
    else "'#{String(value).replace /'/g, "''"}'"

# Swap each `?` for its value. One pass over the SQL, so a `?` inside a
# value that has already gone in is never taken for a placeholder.
bindParameters = (sql, params = []) ->
  return sql unless params.length
  used = 0
  bound = sql.replace /\?/g, ->
    if used >= params.length
      throw new Error "SQL has more placeholders (?) than provided parameters (#{params.length})"
    sqlLiteral params[used++]
  if used < params.length
    throw new Error "Provided #{params.length} parameters but SQL only has #{used} placeholders (?)"
  bound

# ── Running sqlite3 ──────────────────────────────────────────────────────

# Start `sqlite3` with `sql` on its stdin and wait for it.
runSqlite = (args, sql) ->
  result = spawnSync 'sqlite3', args, { input: sql, encoding: 'utf8', maxBuffer: MAX_BUFFER_BYTES }
  if result.error?.code is 'ENOBUFS'
    throw new Error 'sqlite3 error: the output passed the 10 MiB limit'
  if result.error
    throw new Error "sqlite3 error: could not run sqlite3 (#{result.error.code ? result.error.message})"
  { stdout: result.stdout, stderr: result.stderr, code: result.status }

# Run one statement and return its rows. A statement that returns no rows
# gives [].
queryOnce = (dbPath, sql, params, logger) ->
  { stdout, stderr, code } = runSqlite ['-json', dbPath], bindParameters sql, params
  if stderr.trim()
    throw new Error "sqlite3 error (exit #{code}): #{stderr.trim()}" unless code is 0
    logger.warn '[sqlite] Warning:', stderr.trim()
  return [] unless stdout.trim()
  try
    JSON.parse stdout
  catch err
    logger.error '[sqlite] Failed to parse JSON output:', stdout
    throw new Error "Failed to parse SQLite JSON output: #{err}"

# Block this thread for `ms` milliseconds.
sleep = (ms) -> Atomics.wait new Int32Array(new SharedArrayBuffer 4), 0, 0, ms

isBusy = (message) ->
  ['database is locked', 'SQLITE_BUSY', 'database is busy'].some (sign) -> message.includes sign

# Try `operation`. If the database was busy, wait 100, 200, then 400 ms and
# try again. Any other error goes straight to the caller.
withRetry = (logger, operation) ->
  failure = null
  for attempt in [0...MAX_ATTEMPTS]
    try
      return operation()
    catch err
      failure = err
      throw err unless isBusy String err.message
      backoff = 2 ** attempt * 100
      logger.warn "[sqlite] Database busy, retrying in #{backoff}ms (attempt #{attempt + 1}/#{MAX_ATTEMPTS})"
      sleep backoff
  throw failure

# ── The database ─────────────────────────────────────────────────────────

# Open the database at `dbPath`. Returns the four things a story may do:
#
#   db.query(sql, params)   every row
#   db.get(sql, params)     the first row, or undefined
#   db.run(sql, params)     nothing; for INSERT, UPDATE and DELETE
#   db.applySchema(file)    run a .sql file
#
# Opening turns on write-ahead logging, so the extension can read while
# `way` writes. The busy timeout is asked for too; it only lasts for the
# process that asks, so the retry above is what really handles a busy file.
openDatabase = (dbPath, logger = SILENT) ->
  query = (sql, params = []) -> withRetry logger, -> queryOnce dbPath, sql, params, logger
  db =
    path: dbPath
    query: query
    get: (sql, params = []) -> query(sql, params)[0]
    run: (sql, params = []) ->
      query sql, params
      return
    applySchema: (file) ->
      logger.log "[sqlite] Applying schema from file: #{file}"
      { stderr, code } = runSqlite [dbPath], fs.readFileSync file, 'utf8'
      throw new Error "Schema apply failed (exit #{code}): #{stderr.trim()}" unless code is 0
      if stderr.trim() and not stderr.includes 'Parse error'
        logger.warn '[sqlite] Schema warning:', stderr.trim()
      logger.log '[sqlite] Schema applied successfully'
      return
  query 'PRAGMA journal_mode=WAL'
  query 'PRAGMA busy_timeout=5000'
  logger.log '[sqlite] Initialised with WAL mode'
  db

# Is `sqlite3` installed? Returns { available, version }.
checkSqlite3Available = ->
  result = spawnSync 'sqlite3', ['-version'], { encoding: 'utf8' }
  return { available: no } if result.error or result.status isnt 0
  { available: yes, version: result.stdout.trim().split(' ')[0] }

module.exports = { openDatabase, checkSqlite3Available, bindParameters, sqlLiteral, withRetry, isBusy }

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# { openDatabase, bindParameters, checkSqlite3Available } = require './src/sqlite'
#
# # 1. Is sqlite3 there?
# checkSqlite3Available()                         # → { available: true, version: '3.x.y' }
#
# # 2. A scratch database: quotes in a value are safe
# db = openDatabase '/tmp/way-repl.db'
# db.run 'CREATE TABLE IF NOT EXISTS t (id INTEGER, name TEXT)'
# db.run 'INSERT INTO t VALUES (?, ?)', [1, "O'Reilly"]
# db.query 'SELECT * FROM t'                      # → [ { id: 1, name: "O'Reilly" } ]
# db.get('SELECT count(*) AS n FROM t').n         # → 1
#
# # 3. What a bound statement looks like
# bindParameters 'SELECT ? AS a, ? AS b', ["it's", null]   # → "SELECT 'it''s' AS a, NULL AS b"
