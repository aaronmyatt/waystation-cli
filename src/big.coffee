# ──────────────────────────────────────────────────────────────────────────
# The big file: what `way` does, one story after another.
#
# HOW IT IS LAID OUT
#   • The stories are the capabilities folders: capabilities/<slug>/<slug>.feature.
#     Each has a section here, in folder order. A section opens with a
#     comment that is the word "Feature", a colon, and the story's name word
#     for word. Inside it every Rule of the story has a comment of the same
#     shape, in order, and a scenario may have one above the code it starts in.
#   • To find a story's code, search this file for its name, or run the finder:
#       npm run entry -- "Capture a range"
#   • A story is plain functions: (input, deps) in, a result out. `deps` holds
#     the outside world as plain values (see src/cli.coffee, `liveDeps`):
#       deps.openDb()   → { query, get, run, applySchema }   src/sqlite.coffee
#       deps.run(cmd, args, opts) → { ok, stdout, stderr }   a child process
#       deps.env, deps.cwd, deps.log
#     A test passes fakes in their place. Nothing here prints or exits.
#   • A multi-step story lists its stages at call time (`runStages ctx, deps,
#     [a, b, c]`), so a stage may be defined further down the file.
#   • Node built-ins are used as namespaces (`fs.`, `path.`), never unpacked,
#     so a local variable can never overwrite one.
#
# WHAT IS CHECKED (npm test)
#   • tests/big_file.test.coffee   every heading names a real story, Rule or
#                                  scenario; sections follow folder order;
#                                  helpers stay under half this file's size.
#   • tests/big_shape.test.coffee  functions stay short; no function assigns
#                                  to a top-level name; every function is
#                                  exported at the bottom.
#   • tests/big.test.coffee        each scenario runs as a test of the same name.
#
# WHAT LIVES ELSEWHERE, AND WHY
#   • src/big_helpers.coffee       code two or more stories call.
#   • src/cli.coffee               the edge and the dispatcher: reads the
#                                  command line, calls one story, prints the
#                                  result, sets the exit status.
#   • src/sqlite.coffee            third-party integration: drives the
#                                  `sqlite3` program.
#   • schema.sql                   the data model. The VS Code extension and
#                                  the backend read the same tables.
#   • scripts/render/coffee/       the renderers. They are separate programs
#                                  that read `way export <flow> --json`, so
#                                  they never load this file.
#   • bin/way                      three lines that start src/cli.coffee.
#
# References:
#   • The workflow:     https://github.com/aaronmyatt/bigolfile
#   • CoffeeScript 2:   https://coffeescript.org/
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
{
  runStages, jpGet, P, openDb
  resolveFlowId, loadAggregate, generateFlowMarkdown, showInTerminal
} = require './big_helpers'

# Feature: List flows
#
# The plain list is a table for people. --plain and --json are for scripts:
# no header, no sentence. Archived flows are left out and archived steps are
# not counted.

# Rule: The default list is a table

listFlows = (input, deps) ->
  flows = getFlowsWithCounts openDb deps
  return { stdout: "#{JSON.stringify withIsoTimes(flows), null, 2}\n" } if input.json
  return { stdout: plainRows flows } if input.plain
  { stdout: flowsTable flows }

# Scenario: Archived flows are left out
# One row per flow, with its number of steps as `matchCount`. The order is
# by `updated_at` as it is stored, latest first.
# Ref: https://sqlite.org/lang_select.html#join
getFlowsWithCounts = (db) ->
  db.query """
    SELECT f.*, COUNT(fm.id) AS matchCount
    FROM flows f
    LEFT JOIN flow_matches fm ON f.id = fm.flows_id AND fm.archived = 0
    WHERE f.archived = 0
    GROUP BY f.id
    ORDER BY f.updated_at DESC
  """

# Scenario: List flows newest first
# Scenario: No flows yet
# The ID and NAME columns are as wide as their longest value.
flowsTable = (flows) ->
  return 'No flows yet. Try `way add <path>:<line>` to create one.\n' unless flows.length
  idWidth = Math.max 2, ((flow.id ? '').length for flow in flows)...
  nameWidth = Math.max 4, (flow.name.length for flow in flows)...
  row = (id, name, steps, updated) ->
    "#{id.padEnd idWidth}  #{name.padEnd nameWidth}  #{steps.padEnd 5}  #{updated}"
  header = row 'ID', 'NAME', 'STEPS', 'UPDATED'
  lines = [header, '-'.repeat header.length]
  for flow in flows
    lines.push row flow.id ? '', flow.name, String(flow.matchCount), toIso8601 flow.updated_at
  lines.join('\n') + '\n'

# Rule: --plain and --json are for scripts

# Scenario: List as tab-separated lines
# Scenario: No flows prints nothing with --plain
# No header, so `cut -f2` and `wc -l` work on every line the same.
plainRows = (flows) ->
  rows = for flow in flows
    "#{flow.id ? ''}\t#{flow.name}\t#{flow.matchCount}\t#{toIso8601 flow.updated_at}\n"
  rows.join ''

# Scenario: List as JSON
# Scenario: No flows is an empty array
withIsoTimes = (flows) ->
  for flow in flows
    { flow..., created_at: toIso8601(flow.created_at), updated_at: toIso8601(flow.updated_at) }

# Rule: Timestamps read the same however they were stored

# Scenario: A SQLite timestamp is read as UTC
# Scenario: A timestamp that cannot be read is shown as stored
# SQLite writes "2026-06-30 11:56:25", in UTC but with nothing to say so;
# rows synced from the extension hold "2026-04-07T13:33:26.423Z". Read as it
# stands, the first would be taken for local time, so it is made explicit
# before it is parsed.
# Ref: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Date/Date#date_time_string_format
toIso8601 = (stamp) ->
  return '' unless stamp
  candidate = if stamp.includes 'T' then stamp else stamp.replace(' ', 'T') + 'Z'
  parsed = new Date candidate
  if Number.isNaN parsed.getTime() then stamp else parsed.toISOString()

# Feature: Set up the database
#
# `way init` makes the folder and the file, lays down the tables, and brings
# an older database up to date. It is safe to run at any time: a database
# that is already there is copied to a backup first.
#
# The stages run in the order `setUpDatabase` lists them. They are grouped
# below by the Rule they serve, which is not quite that order: the check for
# sqlite3 runs after the backup, and before anything is opened.

setUpDatabase = (input, deps) ->
  ctx = runStages {}, deps, [
    resolvePaths
    ensureStorageDir
    createTimestampedBackup
    cleanupOldBackups
    ensureSqlite3Available
    openAndApplySchema
    ensureLocalOnlyColumn
    ensureSyncedAtColumn
    cleanupOrphanedFlowMatches
  ]
  { stdout: "Initialised at #{ctx.dbPath}\n" }

# Rule: The database lives in the home folder unless --db says otherwise

# Scenario: Set up in the home folder
# Scenario: Set up at a path given with --db
# Scenario: No home folder and no --db
resolvePaths = (ctx, deps) ->
  home = deps.env.HOME ? deps.env.USERPROFILE
  if not home and not deps.dbPath
    throw new Error 'Cannot resolve database path: $HOME is unset and no dbPath given.'
  storageDir = if home then path.join home, '.waystation' else deps.cwd
  { ctx..., storageDir, dbPath: deps.dbPath ? path.join storageDir, 'way.db' }

# The folder under HOME is made even when --db points somewhere else. Old
# backups are looked for in it (see `cleanupOldBackups`).
# Ref: https://nodejs.org/api/fs.html#fsmkdirsyncpath-options
ensureStorageDir = (ctx) ->
  fs.mkdirSync ctx.storageDir, { recursive: yes }
  ctx

# Rule: Setting up again is safe

# How many backups to keep.
MAX_BACKUPS_TO_RETAIN = 10

# Scenario: Set up twice keeps a backup
# The copy sits beside the database: way.db → way-backup-<milliseconds>.db.
# Ref: https://nodejs.org/api/fs.html#fscopyfilesyncsrc-dest-mode
createTimestampedBackup = (ctx, deps) ->
  return { ctx..., backupPath: null } unless fs.existsSync ctx.dbPath
  backupPath = ctx.dbPath.replace /\.db$/, "-backup-#{deps.now().getTime()}.db"
  fs.copyFileSync ctx.dbPath, backupPath
  deps.log.log "[init] Backup created: #{backupPath}"
  { ctx..., backupPath }

# Scenario: Only the ten newest backups are kept
# The number in a backup's name is when it was made, so the largest are the
# newest. A failure here never stops the set-up.
cleanupOldBackups = (ctx, deps) ->
  try
    backups = []
    for name in fs.readdirSync ctx.storageDir
      found = /-backup-(\d+)\.db$/.exec name
      backups.push { name, time: parseInt found[1], 10 } if found
    backups.sort (a, b) -> b.time - a.time
    removeBackup ctx.storageDir, backup.name, deps for backup in backups[MAX_BACKUPS_TO_RETAIN..]
  catch err
    deps.log.warn "[init] Backup cleanup skipped: #{err}"
  ctx

removeBackup = (storageDir, name, deps) ->
  try
    fs.rmSync path.join storageDir, name
    deps.log.log "[init] Deleted old backup: #{name}"
  catch err
    deps.log.warn "[init] Failed to delete backup #{name}: #{err}"
  return

# Scenario: An older database gains the new columns
# `CREATE TABLE IF NOT EXISTS` leaves a table that is already there alone,
# so a column added to the schema later is added here, once.
# Ref: https://sqlite.org/pragma.html#pragma_table_info
addFlowsColumnIfMissing = (ctx, deps, column, definition) ->
  rows = ctx.db.query "SELECT COUNT(*) AS count FROM pragma_table_info('flows') WHERE name='#{column}'"
  if rows[0]?.count is 0
    deps.log.log "[init] Adding #{column} column to flows"
    ctx.db.run "ALTER TABLE flows ADD COLUMN #{column} #{definition}"
  ctx

ensureLocalOnlyColumn = (ctx, deps) -> addFlowsColumnIfMissing ctx, deps, 'local_only', 'BOOLEAN DEFAULT FALSE'

ensureSyncedAtColumn = (ctx, deps) -> addFlowsColumnIfMissing ctx, deps, 'synced_at', 'DATETIME'

# Scenario: Steps whose code is gone are removed
# Two machines that captured the same line used to make two matches. Sync
# kept one, and the other machine's step was left pointing at nothing.
cleanupOrphanedFlowMatches = (ctx) ->
  ctx.db.run """
    DELETE FROM flow_matches
    WHERE matches_id IS NOT NULL
      AND matches_id NOT IN (SELECT id FROM matches)
  """
  ctx

# Rule: sqlite3 must be installed

# Scenario: sqlite3 is not installed
ensureSqlite3Available = (ctx, deps) ->
  probe = deps.checkSqlite()
  unless probe.available
    throw new Error 'sqlite3 CLI not found on PATH. Install it (macOS: `brew install sqlite`, ' +
      'Ubuntu/Debian: `sudo apt install sqlite3`, Fedora: `sudo dnf install sqlite`, ' +
      'Arch: `sudo pacman -S sqlite`, Windows: https://sqlite.org/download.html) and re-run.'
  { ctx..., sqliteVersion: probe.version }

# Scenario: Narrate the steps with -v
# `deps.log` is silent unless -v was given; the driver and the stages above
# all speak through it.
openAndApplySchema = (ctx, deps) ->
  db = deps.open ctx.dbPath, deps.log
  db.applySchema deps.schemaPath
  { ctx..., db }

# Feature: Show a flow
#
# `way show` re-walks a saved route: the flow as Markdown, drawn in the
# terminal. --json and --raw give the same flow to scripts.

# Rule: A flow is named by its id or part of its name

# Scenario: No flow named
# Finding the flow is `resolveFlowId`, a helper: Export a flow finds flows
# the same way.
showFlow = (input, deps) ->
  throw new Error 'show: missing <flowId> argument' unless input.flow
  db = openDb deps
  aggregate = loadAggregate db, resolveFlowId db, input.flow
  return { stdout: "#{JSON.stringify aggregate, null, 2}\n" } if input.json
  return { stdout: rawSummary aggregate } if input.raw
  showInTerminal generateFlowMarkdown(aggregate, { export: no, noInlineLinks: yes }), deps

# Rule: The default view is Markdown through the best renderer installed
#
# Both halves are helpers, because `way export --pretty` uses them too:
# `generateFlowMarkdown` writes the Markdown, with no links in the headings,
# and `showInTerminal` tries glow, then bat, then the built-in renderer, and
# last prints the Markdown as it is.

# Rule: --json and --raw are for scripts

# Scenario: Print a field summary with --raw
# A step with a title or a note is stored as a note that also points at its
# code, so it is listed as "[note]" and its title, not as its file.
rawSummary = (aggregate) ->
  lines = ["# #{jpGet aggregate, P.flowName}", "  id: #{jpGet aggregate, P.flowId}"]
  description = jpGet aggregate, P.flowDescription
  lines.push "  description: #{description}" if description
  lines.push "  updated_at: #{jpGet aggregate, P.flowUpdatedAt}", ''
  steps = jpGet(aggregate, P.matches) ? []
  lines.push "Steps (#{steps.length}):"
  for step, index in steps
    kind = jpGet aggregate, P.matchKind index
    what = if kind is 'match'
      "#{jpGet aggregate, P.matchFilePath index}:#{jpGet aggregate, P.matchLineNo index}"
    else
      jpGet(aggregate, P.stepTitle index) or '(untitled)'
    lines.push "  #{index + 1}. [#{kind}] #{what}"
  lines.join('\n') + '\n'

# Feature: Sync flows
#
# Sync is not built. The command only says so, and exits with status 2 so a
# script can tell "not built" from a real failure. It never opens the
# database.

# Scenario: Sync is not built yet
syncFlows = ->
  stderr: 'sync is not yet implemented. Pushing and pulling flows lands in a follow-up.\n'
  code: 2

# Feature: Use way from the terminal
#
# Done wholly at the edge: src/cli.coffee. There, `main` reads the command
# line against `OPTIONS`, prints `USAGE` or the version, hands anything else
# to `dispatch`, and `emit` writes the story's result and sets the exit
# status. A story that throws is printed by `fail` as one "Error:" line.

# One export opens every section to tests. tests/big_shape.test.coffee fails
# if a function above is missing from it.
module.exports = {
  listFlows, getFlowsWithCounts, flowsTable, plainRows, withIsoTimes, toIso8601
  setUpDatabase, resolvePaths, ensureStorageDir, createTimestampedBackup, cleanupOldBackups
  removeBackup, addFlowsColumnIfMissing, ensureLocalOnlyColumn, ensureSyncedAtColumn
  cleanupOrphanedFlowMatches, ensureSqlite3Available, openAndApplySchema
  showFlow, rawSummary
  syncFlows
}

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# way = require './src/big'
# Object.keys way                      # every function in every section
