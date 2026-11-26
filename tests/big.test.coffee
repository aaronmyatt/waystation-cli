# ──────────────────────────────────────────────────────────────────────────
# The scenario tests: one test per scenario, named after it.
#
# `scenarios 'Feature name', { 'Scenario name': -> … }` registers them, so a
# scenario's name finds its test as well as its code:
#
#   npm test -- --test-name-pattern='^Sync flows Sync is not built yet$'
#
# The stories are in the order of the big file. Each test sets up its Given
# steps, calls the code its section holds, and checks the Then steps. Tests
# reach the big file only through its one export, `way`.
#
# Stories done at the edge are tested where they live:
#   • Use way from the terminal        tests/cli.test.coffee
#   • Render a flow to other formats   tests/render.test.coffee
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
assert = require 'node:assert/strict'
way = require '../src/big'
sqlite = require '../src/sqlite'
{ scenarios } = require './support/features'
{ withWorld, recordingLogger } = require './support/world'

# The files in a folder whose names mark them as backups.
backupsIn = (dir) -> (name for name in fs.readdirSync(dir) when /-backup-\d+\.db$/.test name).sort()

# ── Set up the database ──────────────────────────────────────────────────

# The flows table as it was before `local_only` and `synced_at` were added.
OLD_FLOWS_TABLE = """
  CREATE TABLE flows (
    id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT,
    git_repo_root TEXT, git_commit_sha TEXT, git_branch TEXT,
    parent_flow_id INTEGER NULL, parent_flow_match_id TEXT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    archived BOOLEAN DEFAULT FALSE
  )
"""

scenarios 'Set up the database',
  'Set up in the home folder': ->
    withWorld (world) ->
      assert.ok not fs.existsSync path.dirname world.dbPath
      result = way.setUpDatabase {}, world.deps
      assert.ok fs.statSync(world.dbPath).isFile()
      db = world.db()
      tables = (row.name for row in db.query "SELECT name FROM sqlite_master WHERE type = 'table'")
      for table in ['flows', 'matches', 'flow_matches', 'step_contents', 'flow_history', 'tags', 'flow_tags']
        assert.ok table in tables, "expected a #{table} table"
      assert.equal db.get('PRAGMA journal_mode').journal_mode, 'wal'
      assert.deepEqual result, { stdout: "Initialised at #{world.dbPath}\n" }

  'Set up at a path given with --db': ->
    withWorld (world) ->
      other = path.join world.home, 'alt', 'way.db'
      fs.mkdirSync path.dirname other
      result = way.setUpDatabase {}, world.depsWith { dbPath: other }
      assert.ok fs.statSync(other).isFile()
      assert.equal result.stdout, "Initialised at #{other}\n"
      assert.ok not fs.existsSync world.dbPath
      assert.ok fs.statSync(path.dirname world.dbPath).isDirectory()

  'No home folder and no --db': ->
    withWorld (world) ->
      assert.throws (-> way.setUpDatabase {}, world.depsWith { env: {} }),
        { message: 'Cannot resolve database path: $HOME is unset and no dbPath given.' }

  'Set up twice keeps a backup': ->
    withWorld (world) ->
      way.setUpDatabase {}, world.deps
      storage = path.dirname world.dbPath
      assert.deepEqual backupsIn(storage), []
      db = world.db()
      db.run 'INSERT INTO flows (id, name) VALUES (?, ?)', ['f1', 'One']
      db.run 'INSERT INTO flows (id, name) VALUES (?, ?)', ['f2', 'Two']
      result = way.setUpDatabase {}, world.deps
      assert.deepEqual backupsIn(storage), ["way-backup-#{world.deps.now().getTime()}.db"]
      assert.equal world.db().get('SELECT COUNT(*) AS n FROM flows').n, 2
      assert.equal result.stdout, "Initialised at #{world.dbPath}\n"

  'Only the ten newest backups are kept': ->
    withWorld (world) ->
      way.setUpDatabase {}, world.deps
      storage = path.dirname world.dbPath
      fs.writeFileSync path.join(storage, "way-backup-#{1000 + n}.db"), '' for n in [0...12]
      way.setUpDatabase {}, world.deps
      left = backupsIn storage
      assert.equal left.length, 10
      assert.ok "way-backup-#{world.deps.now().getTime()}.db" in left
      assert.ok "way-backup-#{gone}.db" not in left for gone in [1000, 1001, 1002]
      assert.ok 'way-backup-1003.db' in left

  'An older database gains the new columns': ->
    withWorld (world) ->
      fs.mkdirSync path.dirname world.dbPath
      old = world.db()
      old.run OLD_FLOWS_TABLE
      old.run 'INSERT INTO flows (id, name) VALUES (?, ?)', ['f1', 'Old flow']
      logger = recordingLogger()
      way.setUpDatabase {}, world.depsWith { log: logger }
      columns = (row.name for row in world.db().query "SELECT name FROM pragma_table_info('flows')")
      assert.ok 'local_only' in columns
      assert.ok 'synced_at' in columns
      assert.deepEqual world.db().get('SELECT name, local_only, synced_at FROM flows'),
        { name: 'Old flow', local_only: 0, synced_at: null }
      assert.ok '[init] Adding local_only column to flows' in logger.lines
      assert.ok '[init] Adding synced_at column to flows' in logger.lines

  'Steps whose code is gone are removed': ->
    withWorld (world) ->
      way.setUpDatabase {}, world.deps
      db = world.db()
      insert = 'INSERT INTO flow_matches (id, flows_id, matches_id, content_kind, content_id) VALUES (?, ?, ?, ?, ?)'
      db.run insert, ['orphan', 'f1', 'no-such-match', 'match', 'no-such-match']
      db.run insert, ['note', 'f1', null, 'note', 'content-1']
      way.setUpDatabase {}, world.deps
      assert.deepEqual world.db().query('SELECT id FROM flow_matches'), [{ id: 'note' }]

  'sqlite3 is not installed': ->
    withWorld (world) ->
      deps = world.depsWith { checkSqlite: -> { available: no } }
      assert.throws (-> way.setUpDatabase {}, deps), (err) ->
        assert.match err.message, /^sqlite3 CLI not found on PATH\. Install it/
        assert.ok err.message.includes(system), system for system in ['macOS', 'Ubuntu/Debian', 'Fedora', 'Arch', 'Windows']
        assert.equal err.message.split('\n').length, 1
        yes
      assert.ok not fs.existsSync world.dbPath

  'Narrate the steps with -v': ->
    withWorld (world) ->
      way.setUpDatabase {}, world.deps
      logger = recordingLogger()
      result = way.setUpDatabase {}, world.depsWith { log: logger }
      backup = path.join path.dirname(world.dbPath), "way-backup-#{world.deps.now().getTime()}.db"
      assert.deepEqual logger.lines, [
        "[init] Backup created: #{backup}"
        '[sqlite] Initialised with WAL mode'
        "[sqlite] Applying schema from file: #{world.deps.schemaPath}"
        '[sqlite] Schema applied successfully'
      ]
      # Without -v, `deps.log` is silent and this one line is all there is.
      assert.equal result.stdout, "Initialised at #{world.dbPath}\n"

# ── Sync flows ───────────────────────────────────────────────────────────

scenarios 'Sync flows',
  'Sync is not built yet': ->
    result = way.syncFlows()
    assert.match result.stderr, /^sync is not yet implemented.*\n$/
    assert.equal result.stderr.trimEnd().split('\n').length, 1
    assert.equal result.stdout, undefined
    assert.equal result.code, 2
