# ──────────────────────────────────────────────────────────────────────────
# Tests for src/sqlite.coffee: the one file that drives the `sqlite3` program.
#
# The last test reads a database rebuilt from the recorded session
# (tests/golden/session.json). Those rows were written by the Deno build, so
# it shows this driver reads what the old one wrote.
#
# References:
#   • node:test:         https://nodejs.org/api/test.html
#   • fs.mkdtempSync:    https://nodejs.org/api/fs.html#fsmkdtempsyncprefix-options
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
os = require 'node:os'
path = require 'node:path'
assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
{ openDatabase, checkSqlite3Available, bindParameters, withRetry, isBusy } = require '../src/sqlite'
golden = require './support/golden'

# Run `body` with a scratch folder that is removed afterwards.
withTempDir = (body) ->
  dir = fs.mkdtempSync path.join os.tmpdir(), 'way-sqlite-'
  try
    body dir
  finally
    fs.rmSync dir, { recursive: yes, force: yes }

describe 'bindParameters', ->
  it 'leaves SQL with no parameters alone', ->
    assert.equal bindParameters('SELECT 1'), 'SELECT 1'

  it 'quotes text and doubles each quote in it', ->
    assert.equal bindParameters('SELECT ?', ["O'Reilly"]), "SELECT 'O''Reilly'"

  it 'puts numbers in bare, NULL for nothing, and 1 or 0 for true or false', ->
    assert.equal bindParameters('VALUES (?, ?, ?, ?, ?)', [5, null, undefined, yes, no]), 'VALUES (5, NULL, NULL, 1, 0)'

  it 'does not take a question mark inside a value for a placeholder', ->
    assert.equal bindParameters('VALUES (?, ?)', ['why?', 'because']), "VALUES ('why?', 'because')"

  it 'refuses more placeholders than parameters', ->
    assert.throws (-> bindParameters 'VALUES (?, ?)', [1]), /more placeholders \(\?\) than provided parameters \(1\)/

  it 'refuses more parameters than placeholders', ->
    assert.throws (-> bindParameters 'VALUES (?)', [1, 2]), /Provided 2 parameters but SQL only has 1 placeholders/

describe 'withRetry', ->
  quiet = { log: (->), warn: (->), error: (->) }

  it 'tries again when the database is busy', ->
    calls = 0
    answer = withRetry quiet, ->
      calls += 1
      throw new Error 'sqlite3 error (exit 5): database is locked' if calls < 3
      'done'
    assert.equal answer, 'done'
    assert.equal calls, 3

  it 'gives up after three tries', ->
    calls = 0
    assert.throws (-> withRetry quiet, ->
      calls += 1
      throw new Error 'database is busy'), /database is busy/
    assert.equal calls, 3

  it 'passes any other error straight on', ->
    calls = 0
    assert.throws (-> withRetry quiet, ->
      calls += 1
      throw new Error 'no such table: flows'), /no such table/
    assert.equal calls, 1

  it 'knows the three ways sqlite3 says busy', ->
    assert.ok isBusy 'Error: database is locked'
    assert.ok isBusy 'SQLITE_BUSY'
    assert.ok isBusy 'database is busy'
    assert.ok not isBusy 'syntax error'

describe 'openDatabase', ->
  it 'finds the sqlite3 program', ->
    probe = checkSqlite3Available()
    assert.equal probe.available, yes
    assert.match probe.version, /^\d+\.\d+/

  it 'turns on write-ahead logging', ->
    withTempDir (dir) ->
      db = openDatabase path.join dir, 'way.db'
      assert.equal db.get('PRAGMA journal_mode').journal_mode, 'wal'

  it 'runs, queries and gets', ->
    withTempDir (dir) ->
      db = openDatabase path.join dir, 'way.db'
      db.run 'CREATE TABLE t (id INTEGER, name TEXT)'
      db.run 'INSERT INTO t VALUES (?, ?)', [1, "O'Reilly"]
      db.run 'INSERT INTO t VALUES (?, ?)', [2, 'line one\nline two — héllo']
      assert.deepEqual db.query('SELECT * FROM t ORDER BY id'), [
        { id: 1, name: "O'Reilly" }
        { id: 2, name: 'line one\nline two — héllo' }
      ]
      assert.equal db.get('SELECT count(*) AS n FROM t').n, 2
      assert.equal db.get('SELECT * FROM t WHERE id = ?', [9]), undefined
      assert.deepEqual db.query('SELECT * FROM t WHERE id = ?', [9]), []

  it 'reports what sqlite3 says when a statement is wrong', ->
    withTempDir (dir) ->
      db = openDatabase path.join dir, 'way.db'
      assert.throws (-> db.query 'SELECT * FROM missing'), /^Error: sqlite3 error \(exit 1\): .*no such table: missing/

  it 'fails to open a database in a folder that is not there', ->
    withTempDir (dir) ->
      assert.throws (-> openDatabase path.join dir, 'nope', 'way.db'), /sqlite3 error \(exit 1\): .*unable to open database/

  it 'applies a schema file, and tells the logger', ->
    withTempDir (dir) ->
      lines = []
      logger = { log: ((line) -> lines.push line), warn: (->), error: (->) }
      db = openDatabase path.join(dir, 'way.db'), logger
      schema = path.join golden.REPO, 'schema.sql'
      db.applySchema schema
      tables = (row.name for row in db.query "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
      assert.ok table in tables for table in golden.TABLES
      assert.deepEqual lines, [
        '[sqlite] Initialised with WAL mode'
        "[sqlite] Applying schema from file: #{schema}"
        '[sqlite] Schema applied successfully'
      ]

  it 'leaves no temporary files behind', ->
    before = fs.readdirSync(os.tmpdir()).filter (name) -> name.startsWith 'waystation-sqlite-'
    withTempDir (dir) ->
      db = openDatabase path.join dir, 'way.db'
      db.query 'SELECT 1'
    after = fs.readdirSync(os.tmpdir()).filter (name) -> name.startsWith 'waystation-sqlite-'
    assert.equal after.length, before.length

  it 'reads a database the Deno build wrote', ->
    withTempDir (dir) ->
      file = path.join dir, 'way.db'
      rows = JSON.parse fs.readFileSync path.join(golden.GOLDEN, 'session.json'), 'utf8'
      golden.restoreRows file, rows
      db = openDatabase file
      assert.deepEqual db.query('SELECT * FROM flows ORDER BY rowid'), rows.flows
      assert.deepEqual db.query('SELECT * FROM matches ORDER BY rowid'), rows.matches
      range = db.get 'SELECT line FROM matches WHERE file_name = ? AND line_no = ?', ['tool.py', 2]
      assert.match range.line, /héllo — with an em dash/
