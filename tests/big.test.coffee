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

# A world whose database is already set up. `body` gets the world and the
# database, opened directly, to put rows in and read them back.
withDatabase = (body) ->
  withWorld (world) ->
    way.setUpDatabase {}, world.deps
    body world, world.db()

# Store a flow as given. A field left out is stored empty, not defaulted, so
# a test says everything it depends on.
addFlow = (db, flow) ->
  db.run 'INSERT INTO flows (id, name, description, updated_at, archived) VALUES (?, ?, ?, ?, ?)',
    [flow.id, flow.name, flow.description ? null, flow.updated_at ? null, flow.archived ? 0]
  flow.id

# Store `count` note steps on a flow; the last `archived` of them archived.
addNoteSteps = (db, flowId, count, archived = 0) ->
  for index in [0...count]
    db.run 'INSERT INTO flow_matches (id, flows_id, order_index, content_kind, content_id, archived) VALUES (?, ?, ?, ?, ?, ?)',
      ["#{flowId}-step-#{index}", flowId, index, 'note', "content-#{index}", (if index >= count - archived then 1 else 0)]
  return

# ── List flows ───────────────────────────────────────────────────────────

BOOT = '3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23'
RETRY = 'b24533b8-f487-400e-8aa6-c3037d835c8a'

# The two flows the feature file lists.
addBootAndRetry = (db) ->
  addFlow db, { id: RETRY, name: 'Checkout retry', updated_at: '2026-11-25 09:30:00' }
  addNoteSteps db, RETRY, 1
  addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2026-11-26 14:58:21' }
  addNoteSteps db, BOOT, 4

# The last tab-separated field of the one line `way list --plain` prints.
plainUpdated = (world) -> way.listFlows({ plain: yes }, world.deps).stdout.replace(/\n$/, '').split('\t')[3]

scenarios 'List flows',
  'List flows newest first': ->
    withDatabase (world, db) ->
      addBootAndRetry db
      assert.equal way.listFlows({}, world.deps).stdout, """
        ID                                    NAME              STEPS  UPDATED
        ----------------------------------------------------------------------
        #{BOOT}  Server boot path  4      2026-11-26T14:58:21.000Z
        #{RETRY}  Checkout retry    1      2026-11-25T09:30:00.000Z

      """

  'No flows yet': ->
    withDatabase (world) ->
      assert.deepEqual way.listFlows({}, world.deps),
        { stdout: 'No flows yet. Try `way add <path>:<line>` to create one.\n' }

  'Archived flows are left out': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'old', name: 'Old idea', updated_at: '2026-11-26 10:00:00', archived: 1 }
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2026-11-26 14:58:21' }
      addNoteSteps db, BOOT, 4, 1
      { stdout } = way.listFlows {}, world.deps
      assert.ok not stdout.includes 'Old idea'
      assert.match stdout, /Server boot path  3 /

  'The database is not set up': ->
    withWorld (world) ->
      assert.throws (-> way.listFlows {}, world.deps), (err) ->
        assert.match err.message, /^sqlite3 error \(exit 1\):/
        assert.ok err.message.includes 'unable to open database'
        assert.ok err.message.includes world.dbPath
        yes

  'List as tab-separated lines': ->
    withDatabase (world, db) ->
      addBootAndRetry db
      assert.equal way.listFlows({ plain: yes }, world.deps).stdout,
        "#{BOOT}\tServer boot path\t4\t2026-11-26T14:58:21.000Z\n" +
        "#{RETRY}\tCheckout retry\t1\t2026-11-25T09:30:00.000Z\n"

  'No flows prints nothing with --plain': ->
    withDatabase (world) ->
      assert.deepEqual way.listFlows({ plain: yes }, world.deps), { stdout: '' }

  'List as JSON': ->
    withDatabase (world, db) ->
      addBootAndRetry db
      { stdout } = way.listFlows { json: yes }, world.deps
      flows = JSON.parse stdout
      assert.equal stdout, JSON.stringify(flows, null, 2) + '\n'
      assert.deepEqual (flow.name for flow in flows), ['Server boot path', 'Checkout retry']
      for column in ['id', 'name', 'description', 'git_branch', 'archived', 'local_only', 'created_at', 'updated_at']
        assert.ok column of flows[0], column
      assert.equal flows[0].matchCount, 4
      assert.equal flows[0].updated_at, '2026-11-26T14:58:21.000Z'
      assert.match flows[0].created_at, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/

  'No flows is an empty array': ->
    withDatabase (world) ->
      assert.deepEqual way.listFlows({ json: yes }, world.deps), { stdout: '[]\n' }

  '--json wins over --plain': ->
    withDatabase (world, db) ->
      addBootAndRetry db
      both = way.listFlows { json: yes, plain: yes }, world.deps
      assert.deepEqual both, way.listFlows { json: yes }, world.deps
      assert.ok Array.isArray JSON.parse both.stdout

  'A SQLite timestamp is read as UTC': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'f1', name: 'One', updated_at: '2026-06-30 11:56:25' }
      zone = process.env.TZ
      try
        # Node re-reads TZ when it is set: https://nodejs.org/api/cli.html#tz
        for place in ['UTC', 'America/New_York', 'Asia/Tokyo']
          process.env.TZ = place
          assert.equal plainUpdated(world), '2026-06-30T11:56:25.000Z', place
      finally
        if zone? then process.env.TZ = zone else delete process.env.TZ

  'An ISO timestamp is unchanged': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'f1', name: 'One', updated_at: '2026-04-07T13:33:26.423Z' }
      assert.equal plainUpdated(world), '2026-04-07T13:33:26.423Z'

  'A missing timestamp is blank': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'f1', name: 'One' }
      assert.equal way.listFlows({ plain: yes }, world.deps).stdout, 'f1\tOne\t0\t\n'
      assert.match way.listFlows({}, world.deps).stdout, /\nf1  One   0      \n$/
      assert.equal JSON.parse(way.listFlows({ json: yes }, world.deps).stdout)[0].updated_at, ''

  'A timestamp that cannot be read is shown as stored': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'f1', name: 'One', updated_at: 'not a date' }
      assert.equal plainUpdated(world), 'not a date'
      assert.ok not way.listFlows({}, world.deps).stdout.includes 'Invalid Date'
      assert.equal way.toIso8601('not a date'), 'not a date'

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
