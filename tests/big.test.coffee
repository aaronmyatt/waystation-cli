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
crypto = require 'node:crypto'
assert = require 'node:assert/strict'
way = require '../src/big'
cli = require '../src/cli'
{ scenarios } = require './support/features'
{ REPO, withWorld, recordingLogger, runWay } = require './support/world'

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

# Store a step that points at code, as `way add` would. With a `title` or a
# `body` it is stored the way `way add --title/--desc` stores it: as a note
# that also points at the code.
addCodeStep = (db, flowId, index, step) ->
  matchId = "#{flowId}-match-#{index}"
  meta = step.meta ? {
    context_lines: step.lines ? ['const before = 1;', 'boot();', 'const after = 2;']
    context_start_line: (step.line ? 5) - 1
    matched_index_in_context: 1
    language: step.language ? 'typescript'
  }
  db.run """
    INSERT INTO matches (id, line, file_path, repo_relative_file_path, file_name, line_no,
                         grep_meta, git_repo_root, git_commit_sha, git_branch)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  """, [
    matchId, step.text ? "boot(); // #{flowId} #{index}", step.file ? '/work/demo/src/server.ts', step.relative ? 'src/server.ts',
    'server.ts', step.line ? 5, (if meta then JSON.stringify meta else null),
    step.repo ? 'acme/demo', step.sha ? 'abc1234', step.branch ? 'main'
  ]
  noted = step.title? or step.body?
  if noted
    db.run 'INSERT INTO step_contents (id, kind, title, body) VALUES (?, ?, ?, ?)',
      ["#{flowId}-content-#{index}", 'note', step.title ? null, step.body ? null]
  db.run """
    INSERT INTO flow_matches (id, flows_id, matches_id, order_index, content_kind, content_id, archived)
    VALUES (?, ?, ?, ?, ?, ?, 0)
  """, [
    "#{flowId}-step-#{index}", flowId, matchId, index
    (if noted then 'note' else 'match'), (if noted then "#{flowId}-content-#{index}" else matchId)
  ]
  return

# Store a step that is only a note: no code behind it.
addNote = (db, flowId, index, title, body) ->
  db.run 'INSERT INTO step_contents (id, kind, title, body) VALUES (?, ?, ?, ?)',
    ["#{flowId}-content-#{index}", 'note', title, body]
  db.run 'INSERT INTO flow_matches (id, flows_id, order_index, content_kind, content_id, archived) VALUES (?, ?, ?, ?, ?, 0)',
    ["#{flowId}-step-#{index}", flowId, index, 'note', "#{flowId}-content-#{index}"]
  return

# A stand-in for `deps.run` that keeps every call. Only the programs named
# in `working` succeed.
fakeRun = (working = []) ->
  calls = []
  run = (command, args, options = {}) ->
    calls.push { command, args, input: options.input }
    { ok: command in working, stdout: '', stderr: '' }
  { calls, run }

# The name of the flow a `show` call shows.
shownName = (world, flow) -> JSON.parse(way.showFlow({ flow, json: yes }, world.deps).stdout).flow.name

# The id the feature files use for their example flow.
BOOT = '3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23'

# ── Add a waypoint ───────────────────────────────────────────────────────

# A ten-line file: "const line1 = 1;" … "const line10 = 10;". No line break
# after line 10, so the file has ten lines, not eleven.
TEN_LINES = ("const line#{n} = #{n};" for n in [1..10])

# A world with the database set up and `src/server.ts` in it, outside any
# git checkout. `body` gets a function that adds a waypoint there.
withServerFile = (body) ->
  withDatabase (world, db) ->
    file = world.write 'src/server.ts', TEN_LINES.join '\n'
    add = (input, deps = world.deps) -> way.addWaypoint input, deps
    body { world, db, file, add }

# The one row in `matches`, with its context read out of `grep_meta`.
storedMatch = (db) ->
  rows = db.query 'SELECT * FROM matches'
  assert.equal rows.length, 1
  { rows[0]..., meta: JSON.parse rows[0].grep_meta }

counts = (db) ->
  count = (table) -> db.get("SELECT COUNT(*) AS n FROM #{table}").n
  { flows: count('flows'), matches: count('matches'), steps: count('flow_matches') }

NOTHING_STORED = { flows: 0, matches: 0, steps: 0 }

# A stand-in for `deps.run` that answers git and gh from a table of
# "command and arguments" → output. Anything not in the table fails. Every
# call is kept, in order.
scriptedGit = (answers) ->
  calls = []
  run = (command, args) ->
    asked = "#{command} #{args.join ' '}"
    calls.push asked
    if asked of answers then { ok: yes, stdout: "#{answers[asked]}\n", stderr: '' } else { ok: no, stdout: '', stderr: '' }
  { calls, run }

# The answers a checkout gives before the remote is asked for.
IN_A_CHECKOUT = (top) ->
  'git rev-parse --is-inside-work-tree': 'true'
  'git rev-parse --show-toplevel': top
  'git rev-parse HEAD': '548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2'
  'git rev-parse --abbrev-ref HEAD': 'main'

# The real `deps.run`, but with `gh` out of reach, so no test asks GitHub.
gitWithoutGh = (command, args, options) ->
  if command is 'gh' then { ok: no, stdout: '', stderr: '' } else cli.runCommand command, args, options

scenarios 'Add a waypoint',
  'Capture one line with three lines either side': ->
    withServerFile ({ db, file, add }) ->
      add { spec: 'src/server.ts:5' }
      match = storedMatch db
      assert.deepEqual [match.line, match.line_no], ['const line5 = 5;', 5]
      assert.deepEqual [match.file_path, match.file_name], [file, 'server.ts']
      assert.deepEqual match.meta.context_lines, TEN_LINES[1..7]
      assert.deepEqual [match.meta.context_start_line, match.meta.matched_index_in_context], [2, 3]

  'Capture near the top of a file': ->
    withServerFile ({ db, add }) ->
      add { spec: 'src/server.ts:1' }
      { meta } = storedMatch db
      assert.deepEqual meta.context_lines, TEN_LINES[0..3]
      assert.deepEqual [meta.context_start_line, meta.matched_index_in_context], [1, 0]

  'Capture near the end of a file': ->
    withServerFile ({ db, add }) ->
      add { spec: 'src/server.ts:10' }
      { meta } = storedMatch db
      assert.deepEqual meta.context_lines, TEN_LINES[6..9]
      assert.deepEqual [meta.context_start_line, meta.matched_index_in_context], [7, 3]

  'Capture a range': ->
    withServerFile ({ db, add }) ->
      add { spec: 'src/server.ts:2:5' }
      match = storedMatch db
      assert.deepEqual match.meta.context_lines, TEN_LINES[1..4]
      assert.deepEqual [match.meta.context_start_line, match.meta.matched_index_in_context], [2, 0]
      assert.equal match.line_no, 2
      assert.equal match.line, TEN_LINES[1..4].join '\n'

  'The language follows the file extension': ->
    withServerFile ({ world, db, add }) ->
      world.write 'tools/report.py', 'import sys\nprint(sys.argv)\n'
      add { spec: 'tools/report.py:2' }
      assert.equal storedMatch(db).meta.language, 'python'
    assert.equal way.detectLanguage('a/b.ts'), 'typescript'
    assert.equal way.detectLanguage('README.MD'), 'markdown'
    assert.equal way.detectLanguage('data.xyz'), 'text'
    assert.equal way.detectLanguage('Makefile'), 'text'

  'A spec that is not path:line': ->
    withServerFile ({ db, add }) ->
      assert.throws (-> add { spec: 'src/server.ts' }),
        { message: 'add: malformed spec "src/server.ts" (expected <path>:<line>)' }
      assert.throws (-> add { spec: 'src/server.ts:abc' }), { message: 'add: invalid line number "abc"' }
      assert.throws (-> add { spec: 'src/server.ts:0' }), { message: 'add: invalid line number "0"' }
      assert.throws (-> add {}), { message: 'add: expected <path>:<line>[:<endLine>] argument' }
      assert.deepEqual counts(db), NOTHING_STORED

  'A range that ends before it starts': ->
    withServerFile ({ db, add }) ->
      assert.throws (-> add { spec: 'src/server.ts:5:2' }),
        { message: 'add: invalid end line "2" (must be ≥ start line 5)' }
      assert.deepEqual counts(db), NOTHING_STORED

  'A line past the end of the file': ->
    withServerFile ({ db, add }) ->
      assert.throws (-> add { spec: 'src/server.ts:999' }),
        { message: 'add: line 999 out of range (file has 10 lines)' }
      assert.deepEqual counts(db), NOTHING_STORED

  'A range past the end of the file': ->
    withServerFile ({ db, add }) ->
      assert.throws (-> add { spec: 'src/server.ts:5:999' }),
        { message: 'add: end line 999 out of range (file has 10 lines)' }
      assert.deepEqual counts(db), NOTHING_STORED

  'A file that cannot be read': ->
    withServerFile ({ world, db, add }) ->
      assert.throws (-> add { spec: 'src/missing.ts:1' }), (err) ->
        assert.ok err.message.includes path.join world.home, 'src', 'missing.ts'
        yes
      assert.deepEqual counts(db), NOTHING_STORED

  'Capture inside a GitHub repository': ->
    withServerFile ({ world, db }) ->
      git = (args...) -> cli.runCommand 'git', args, { cwd: world.home }
      git 'init', '-q', '-b', 'main'
      git 'add', '.'
      git '-c', 'user.name=T', '-c', 'user.email=t@example.com', 'commit', '-q', '-m', 'One'
      git 'remote', 'add', 'origin', 'git@github.com:acme/demo.git'
      way.addWaypoint { spec: 'src/server.ts:5' }, world.depsWith { run: gitWithoutGh }
      match = storedMatch db
      assert.deepEqual [match.git_repo_root, match.git_branch], ['acme/demo', 'main']
      assert.equal match.git_commit_sha, git('rev-parse', 'HEAD').stdout.trim()
      assert.match match.git_commit_sha, /^[0-9a-f]{40}$/
      assert.equal match.repo_relative_file_path, 'src/server.ts'

  'The remote is found by trying five sources in order': ->
    withServerFile ({ world, db }) ->
      fake = scriptedGit { IN_A_CHECKOUT(world.home)..., 'git remote get-url origin': 'git@github.com:acme/demo.git' }
      way.addWaypoint { spec: 'src/server.ts:5' }, world.depsWith { run: fake.run }
      assert.deepEqual fake.calls[4..], [
        'gh repo view --json url -q .url'
        'gh repo view --json nameWithOwner -q .nameWithOwner'
        'git remote get-url origin'
      ]
      assert.equal storedMatch(db).git_repo_root, 'acme/demo'
    # With no answer anywhere, all five are tried and the folder stands in.
    withServerFile ({ world, db }) ->
      fake = scriptedGit { IN_A_CHECKOUT(world.home)..., 'git remote': 'upstream\nfork' }
      way.addWaypoint { spec: 'src/server.ts:5' }, world.depsWith { run: fake.run }
      assert.deepEqual fake.calls[4..], [
        'gh repo view --json url -q .url'
        'gh repo view --json nameWithOwner -q .nameWithOwner'
        'git remote get-url origin'
        'git config --get remote.origin.url'
        'git remote'
        'git remote get-url upstream'
      ]
      assert.equal storedMatch(db).git_repo_root, world.home

  'Capture outside any repository': ->
    withDatabase (world, db) ->
      file = world.write 'notes/todo.md', '# Todo\n- call Ada\n'
      way.addWaypoint { spec: "#{file}:2" }, world.depsWith { run: gitWithoutGh }
      match = storedMatch db
      assert.deepEqual [match.git_commit_sha, match.git_branch, match.git_repo_root], ['unknown', 'unknown', null]
      assert.equal match.repo_relative_file_path, file

  'A file outside the repository keeps its full path': ->
    withServerFile ({ world, db, file }) ->
      fake = scriptedGit { IN_A_CHECKOUT('/somewhere/else/demo')..., 'git remote get-url origin': 'git@github.com:acme/demo.git' }
      way.addWaypoint { spec: "#{file}:5" }, world.depsWith { run: fake.run }
      match = storedMatch db
      assert.equal match.repo_relative_file_path, file
      assert.deepEqual [match.git_repo_root, match.git_commit_sha, match.git_branch],
        ['acme/demo', '548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2', 'main']

  'Capture inside this repository': ->
    withDatabase (world, db) ->
      way.addWaypoint { spec: 'README.md:1' }, world.depsWith { cwd: REPO, run: gitWithoutGh }
      match = storedMatch db
      assert.notEqual match.git_commit_sha, 'unknown'
      assert.notEqual match.git_branch, 'unknown'
      assert.equal match.repo_relative_file_path, 'README.md'

  'The first waypoint starts a flow': ->
    withServerFile ({ world, db }) ->
      fake = scriptedGit { IN_A_CHECKOUT(world.home)..., 'git remote get-url origin': 'git@github.com:acme/demo.git' }
      way.addWaypoint { spec: 'src/server.ts:5' }, world.depsWith { run: fake.run }
      [flow] = db.query 'SELECT * FROM flows'
      assert.equal flow.name, "New Flow #{world.deps.now().toISOString()}"
      assert.deepEqual [flow.description, flow.local_only], ['Auto-created flow for match', 0]
      match = storedMatch db
      assert.deepEqual [flow.git_repo_root, flow.git_commit_sha, flow.git_branch],
        [match.git_repo_root, match.git_commit_sha, match.git_branch]
      [step] = db.query 'SELECT * FROM flow_matches'
      assert.deepEqual [step.flows_id, step.order_index, step.content_kind, step.matches_id],
        [flow.id, 0, 'match', match.id]

  'Add to a flow with --flow': ->
    withServerFile ({ db, add }) ->
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2026-11-26 14:58:21' }
      addNoteSteps db, BOOT, 3, 2
      add { spec: 'src/server.ts:9', flow: BOOT }
      step = db.get 'SELECT * FROM flow_matches WHERE matches_id IS NOT NULL'
      # Three steps before, two of them archived: one counts.
      assert.deepEqual [step.flows_id, step.order_index], [BOOT, 1]
      assert.equal counts(db).flows, 1

  'Attach a title and a note': ->
    withServerFile ({ db, add }) ->
      result = add { spec: 'src/server.ts:5', title: 'Boot', desc: 'Why the server starts here.' }
      [content] = db.query 'SELECT * FROM step_contents'
      assert.deepEqual [content.kind, content.title, content.body], ['note', 'Boot', 'Why the server starts here.']
      [step] = db.query 'SELECT * FROM flow_matches'
      assert.deepEqual [step.content_kind, step.content_id, step.matches_id], ['note', content.id, storedMatch(db).id]
      assert.ok result.stdout.endsWith ' title="Boot" desc="Why the server starts here."\n'
      long = 'x'.repeat 61
      cut = add { spec: 'src/server.ts:6', desc: long }
      assert.ok cut.stdout.endsWith " desc=\"#{'x'.repeat 60}…\"\n"
      assert.equal db.get('SELECT body FROM step_contents WHERE title IS NULL').body, long

  'Capture the same line twice': ->
    withServerFile ({ db, add }) ->
      hash = (result) -> /^Saved match ([0-9a-f]{32}) /.exec(result.stdout)[1]
      first = add { spec: 'src/server.ts:5' }
      db.run "UPDATE matches SET grep_meta = NULL, line_no = 99, updated_at = '2020-01-01 00:00:00'"
      second = add { spec: 'src/server.ts:5' }
      assert.equal hash(second), hash(first)
      match = storedMatch db
      assert.equal match.line_no, 5
      assert.deepEqual match.meta.context_lines, TEN_LINES[1..7]
      assert.notEqual match.updated_at, '2020-01-01 00:00:00'
      steps = db.query 'SELECT flows_id, matches_id FROM flow_matches'
      assert.deepEqual (step.matches_id for step in steps), [match.id, match.id]
      assert.notEqual steps[0].flows_id, steps[1].flows_id
      assert.equal counts(db).flows, 2

  'Keep a new flow local with --local-only': ->
    withServerFile ({ db, add }) ->
      add { spec: 'src/server.ts:5', localOnly: yes }
      [flow] = db.query 'SELECT id, local_only FROM flows'
      assert.equal flow.local_only, 1
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2026-11-26 14:58:21' }
      add { spec: 'src/server.ts:6', flow: BOOT, localOnly: yes }
      assert.equal counts(db).flows, 2
      assert.equal db.get('SELECT local_only FROM flows WHERE id = ?', [BOOT]).local_only, 0

  'The saved line names the flow': ->
    withDatabase (world, db) ->
      file = world.write 'notes/todo.md', '# Todo\n- call Ada\n'
      result = way.addWaypoint { spec: "#{file}:2" }, world.depsWith { run: gitWithoutGh }
      found = /^Saved match ([0-9a-f]{32}) → flow ([0-9a-f-]{36}) \(step ([0-9a-f-]{36})\)\n$/.exec result.stdout
      assert.ok found, result.stdout
      # https://nodejs.org/api/crypto.html#cryptocreatehashalgorithm-options
      wanted = crypto.createHash('sha256').update("- call Ada|#{file}|unknown").digest('hex')[...32]
      assert.equal found[1], wanted
      assert.equal found[2], db.get('SELECT id FROM flows').id
      assert.equal found[3], db.get('SELECT id FROM flow_matches').id
      assert.equal result.code, undefined

# ── Export a flow ────────────────────────────────────────────────────────

COMMIT = '548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2'
# A step as `way add src/server.ts:5` stores it: line 5 and three either side.
LINE_FIVE =
  text: TEN_LINES[4]
  line: 5
  sha: COMMIT
  meta: { context_lines: TEN_LINES[1..7], context_start_line: 2, matched_index_in_context: 3, language: 'typescript' }

# A step as `way add src/server.ts:2:4` stores it: just those lines.
LINES_TWO_TO_FOUR =
  text: TEN_LINES[1..3].join '\n'
  line: 2
  sha: COMMIT
  meta: { context_lines: TEN_LINES[1..3], context_start_line: 2, matched_index_in_context: 0, language: 'typescript' }

# "Server boot path" with one step at src/server.ts line 5. `step` adds to it.
withBootExport = (step, body) ->
  withDatabase (world, db) ->
    addFlow db, { id: BOOT, name: 'Server boot path', description: 'Auto-created flow for match', updated_at: '2026-11-26 14:58:21' }
    addCodeStep db, BOOT, 0, { LINE_FIVE..., step... }
    body world, db

exported = (world, input) -> way.exportFlow(input, world.deps).stdout
exportedView = (world, flow) -> JSON.parse exported world, { flow, json: yes }

scenarios 'Export a flow',
  'Export by id': ->
    withBootExport {}, (world, db) ->
      assert.match exported(world, { flow: BOOT }), /^# Server boot path\n/
      addFlow db, { id: 'boot', name: 'Short id', updated_at: '2026-01-01 00:00:00' }
      assert.match exported(world, { flow: 'boot' }), /^# Short id\n/

  'Export by part of the name': ->
    withBootExport {}, (world) ->
      assert.match exported(world, { flow: 'boot' }), /^# Server boot path\n/
      assert.match exported(world, { flow: 'BOOT' }), /^# Server boot path\n/

  'The most recently updated match wins': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'a', name: 'Checkout retry A', updated_at: '2026-04-07 13:33:26' }
      addFlow db, { id: 'b', name: 'Checkout retry B', updated_at: '2026-01-01 00:00:00' }
      assert.match exported(world, { flow: 'Checkout retry' }), /^# Checkout retry A\n/

  'No flow matches': ->
    withBootExport {}, (world, db) ->
      assert.throws (-> way.exportFlow { flow: 'zzz' }, world.deps), { message: 'No flow found matching "zzz"' }
      addFlow db, { id: 'gone', name: 'Archived zzz', updated_at: '2026-11-27 08:00:00', archived: 1 }
      assert.throws (-> way.exportFlow { flow: 'zzz' }, world.deps), { message: 'No flow found matching "zzz"' }
      assert.throws (-> way.exportFlow { flow: 'gone' }, world.deps), { message: 'No flow found matching "gone"' }

  'No flow named': ->
    withBootExport {}, (world) ->
      assert.throws (-> way.exportFlow {}, world.deps), { message: 'export: missing <flowId> argument' }

  'Export Markdown with GitHub links': ->
    withBootExport { title: 'Boot', body: 'Why it matters.' }, (world, db) ->
      link = 'https://github.com/acme/demo/blob/main/src/server.ts#L5'
      rows = ("   #{n}: const line#{n} = #{n};" for n in [2..8]).join '\n'
      assert.equal exported(world, { flow: 'Server boot' }), """
        # Server boot path

        > Auto-created flow for match

        ## [Boot](#{link})

        Why it matters.



        [View on GitHub](#{link})
        ```typescript
        #{rows}
        ```
      """ + '\n\n\n'
      # No title: headed by its place. No repository: no links at all.
      addFlow db, { id: 'bare', name: 'Bare', updated_at: '2026-11-26 15:00:00' }
      addCodeStep db, 'bare', 0, { repo: '' }
      bare = exported world, { flow: 'bare' }
      assert.match bare, /\n## Step 1\n/
      assert.ok not bare.includes 'View on GitHub'

  'A flow with no steps': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'e', name: 'Empty', updated_at: '2026-11-26 15:00:00' }
      assert.deepEqual way.exportFlow({ flow: 'Empty' }, world.deps),
        { stdout: '# Empty\n\n_No matches found for this flow._\n' }

  'Leave links out with --no-export-links': ->
    withBootExport { title: 'Boot' }, (world) ->
      plain = exported world, { flow: 'Server boot', exportLinks: no }
      assert.ok not plain.includes 'github.com'
      assert.match plain, /\n## \[Boot\]\(\/\/work\/demo\/src\/server\.ts#L5\)\n/
      assert.match plain, /\nsrc\/server\.ts \+5\n```typescript\n/

  'Add frontmatter with --frontmatter': ->
    withBootExport { title: 'Boot' }, (world, db) ->
      db.run "UPDATE flows SET created_at = '2026-11-26 14:58:12' WHERE id = ?", [BOOT]
      lines = exported(world, { flow: 'Server boot', frontmatter: yes }).split '\n'
      assert.deepEqual lines[0..5], [
        '---'
        "id: \"#{BOOT}\""
        'name: "Server boot path"'
        'local_only: 0'
        'created_at: "2026-11-26 14:58:12"'
        'updated_at: "2026-11-26 14:58:21"'
      ]
      assert.match lines[6], /^flow: \{/
      shown = JSON.parse way.showFlow({ flow: BOOT, json: yes }, world.deps).stdout
      assert.deepEqual JSON.parse(lines[6].replace /^flow: /, ''), shown
      assert.deepEqual lines[7..8], ['---', '# Server boot path']

  'Write to a file with --out': ->
    withBootExport {}, (world) ->
      markdown = exported world, { flow: 'Server boot' }
      result = way.exportFlow { flow: 'Server boot', out: 'boot.md' }, world.deps
      assert.deepEqual result, { stdout: 'Wrote boot.md\n' }
      assert.equal fs.readFileSync(path.join(world.home, 'boot.md'), 'utf8') + '\n', markdown

  'Render in the terminal with --pretty': ->
    withBootExport { title: 'Boot' }, (world) ->
      fake = fakeRun ['glow']
      result = way.exportFlow { flow: 'Server boot', pretty: yes }, world.depsWith { run: fake.run }
      assert.deepEqual result, {}
      assert.deepEqual (call.command for call in fake.calls), ['glow']
      assert.match fake.calls[0].input, /\n## Boot\n/
      assert.match fake.calls[0].input, /\n\[View on GitHub\]\(https:\/\/github\.com\/acme\/demo\/blob\/main\/src\/server\.ts#L5\)\n/
      # The same fallbacks as `way show`: bat next, then built in, then as it is.
      none = fakeRun []
      broken = -> throw new Error 'no renderer'
      raw = way.exportFlow { flow: 'Server boot', pretty: yes }, world.depsWith { run: none.run, renderer: broken }
      assert.deepEqual (call.command for call in none.calls), ['glow', 'bat']
      assert.match raw.stderr, /^\[render\] in-process renderer failed/
      assert.equal raw.stdout, "#{fake.calls[0].input}\n"

  'A step stored in the old context format': ->
    old = { file: 'old.go', line: 20, before: 'a\nb\n', match: 'x := 1', after: 'c', language: 'go' }
    withBootExport { title: 'Old', meta: old }, (world) ->
      assert.match exported(world, { flow: 'Server boot' }),
        /\n> File: old\.go\n> Line: 20\n\n```go\na\nb\nx := 1\nc\n```\n/

  '--pretty with --out': ->
    withBootExport {}, (world) ->
      assert.throws (-> way.exportFlow { flow: 'Server boot', pretty: yes, out: 'boot.md' }, world.deps),
        { message: 'export: --pretty cannot be combined with --out (ANSI escapes are not portable).' }
      assert.ok not fs.existsSync path.join world.home, 'boot.md'

  'Export the view as JSON': ->
    withBootExport {}, (world, db) ->
      addCodeStep db, BOOT, 1, { file: '/work/demo/lib/util.ts', relative: 'lib/util.ts' }
      addCodeStep db, BOOT, 2, { text: 'again();' }
      stdout = exported world, { flow: 'Server boot', json: yes }
      view = JSON.parse stdout
      assert.equal stdout, JSON.stringify(view, null, 2) + '\n'
      assert.deepEqual Object.keys(view),
        ['name', 'description', 'descriptionSpans', 'repo', 'branch', 'commit', 'updatedAt', 'files', 'steps']
      for step in view.steps
        assert.deepEqual Object.keys(step),
          ['n', 'body', 'blocks', 'title', 'file', 'line', 'endLine', 'ref', 'url', 'lang', 'lines', 'startLine', 'hitIndex']
      [first] = view.steps
      assert.deepEqual [first.file, first.line, first.ref, first.title], ['src/server.ts', 5, 'src/server.ts:5', 'server.ts:5']
      assert.deepEqual first.lines, TEN_LINES[1..7]
      assert.deepEqual [first.startLine, first.hitIndex, first.endLine], [2, 3, null]
      assert.equal first.url, "https://github.com/acme/demo/blob/#{COMMIT}/src/server.ts#L5"
      assert.deepEqual view.files, ['src/server.ts', 'lib/util.ts']

  'Write the view with --out': ->
    withBootExport {}, (world) ->
      json = exported world, { flow: 'Server boot', json: yes }
      result = way.exportFlow { flow: 'Server boot', json: yes, out: 'flow.json' }, world.deps
      assert.deepEqual result, { stdout: 'Wrote flow.json\n' }
      assert.equal fs.readFileSync(path.join(world.home, 'flow.json'), 'utf8'), json

  'A range has an end line and no focal line': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'r', name: 'Range', updated_at: '2026-11-26 15:00:00' }
      addCodeStep db, 'r', 0, LINES_TWO_TO_FOUR
      [step] = exportedView(world, 'Range').steps
      assert.deepEqual [step.line, step.endLine, step.ref], [2, 4, 'src/server.ts:2-4']
      assert.deepEqual [step.lines, step.startLine], [TEN_LINES[1..3], 2]
      assert.equal step.hitIndex, -1
      assert.ok step.url.endsWith '#L2-L4'

  'A note-only step has no code': ->
    withDatabase (world, db) ->
      addFlow db, { id: 'n', name: 'Notes', updated_at: '2026-11-26 15:00:00' }
      addNote db, 'n', 0, 'Just a note', 'No code here.'
      [step] = exportedView(world, 'Notes').steps
      assert.deepEqual [step.title, step.body], ['Just a note', 'No code here.']
      assert.deepEqual [step.file, step.line, step.endLine, step.ref, step.url], [null, null, null, null, null]
      assert.deepEqual [step.lines, step.lang, step.hitIndex], [[], 'text', -1]

  'A note is parsed into blocks': ->
    note = 'Why **this** line.\n\n- first\n- second'
    withBootExport { title: 'Boot', body: note }, (world) ->
      [step] = exportedView(world, 'Server boot').steps
      assert.equal step.body, note
      assert.deepEqual step.blocks, [
        { t: 'p', spans: [{ t: 'text', v: 'Why ' }, { t: 'strong', v: 'this' }, { t: 'text', v: ' line.' }] }
        { t: 'ul', items: [[{ t: 'text', v: 'first' }], [{ t: 'text', v: 'second' }]] }
      ]
    assert.deepEqual (block.t for block in way.parseBlocks '1. one\n2) two\n\n```sh\nway list\n```\n\nEnd.'),
      ['ol', 'code', 'p']
    assert.deepEqual way.parseBlocks('```sh\nway list\n```')[0], { t: 'code', lang: 'sh', v: 'way list' }
    assert.deepEqual way.parseInline('`a` *b* [c](d) order_index'), [
      { t: 'code', v: 'a' }, { t: 'text', v: ' ' }, { t: 'em', v: 'b' }, { t: 'text', v: ' ' }
      { t: 'link', v: 'c', href: 'd' }, { t: 'text', v: ' order_index' }
    ]

  'An unsafe link becomes plain text': ->
    note = 'See [docs](https://example.com) and [click](javascript:evil).'
    withBootExport { body: note }, (world) ->
      [step] = exportedView(world, 'Server boot').steps
      assert.deepEqual step.blocks[0].spans, [
        { t: 'text', v: 'See ' }
        { t: 'link', v: 'docs', href: 'https://example.com' }
        { t: 'text', v: ' and ' }
        { t: 'text', v: '[click](javascript:evil)' }
        { t: 'text', v: '.' }
      ]
    assert.ok way.isSafeHref href for href in ['http://a', 'https://a', 'mailto:a@b', './local.md', '#part']
    assert.ok not way.isSafeHref href for href in ['javascript:x', 'data:text/html,x', 'file:///etc']

  '--json with a Markdown-only flag': ->
    refusal = 'export: --json cannot be combined with --pretty, --frontmatter or --no-export-links (those shape the Markdown output).'
    withWorld (world) ->
      # The database is never opened: this one would say so.
      deps = world.depsWith { open: -> throw new Error 'the database was opened' }
      for flags in [{ frontmatter: yes }, { pretty: yes }, { exportLinks: no }]
        assert.throws (-> way.exportFlow { flow: 'Server boot', json: yes, flags... }, deps), { message: refusal }

# ── List flows ───────────────────────────────────────────────────────────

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

# ── Rename a flow ────────────────────────────────────────────────────────

nameOf = (db, id) -> db.get('SELECT name FROM flows WHERE id = ?', [id]).name

scenarios 'Rename a flow',
  'Rename a flow': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'New Flow 2026-11-26T14:58:12.399Z', updated_at: '2020-01-01 00:00:00' }
      addFlow db, { id: 'other', name: 'Other', updated_at: '2021-01-01 00:00:00' }
      result = way.renameFlow { id: BOOT, name: 'Server boot path' }, world.deps
      assert.deepEqual result, { stdout: "Renamed flow #{BOOT} → \"Server boot path\"\n" }
      assert.equal nameOf(db, BOOT), 'Server boot path'
      # Its time is now, so it leads the list.
      stored = db.get('SELECT updated_at FROM flows WHERE id = ?', [BOOT]).updated_at
      assert.ok Math.abs(Date.parse("#{stored.replace ' ', 'T'}Z") - Date.now()) < 60000
      assert.match way.listFlows({ plain: yes }, world.deps).stdout, new RegExp "^#{BOOT}\t"

  'A name of several words needs no quotes': ->
    withWorld (world) ->
      # The joining is done at the edge, so this one runs the real program.
      env = { HOME: world.home }
      runWay ['init'], { env }
      addFlow world.db(), { id: BOOT, name: 'Old', updated_at: '2020-01-01 00:00:00' }
      result = runWay ['rename', BOOT, 'Server', 'boot', 'path'], { env }
      assert.deepEqual result, { code: 0, stdout: "Renamed flow #{BOOT} → \"Server boot path\"\n", stderr: '' }
      assert.equal nameOf(world.db(), BOOT), 'Server boot path'

  'No flow has that id': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2020-01-01 00:00:00' }
      addFlow db, { id: 'gone', name: 'Archived', updated_at: '2020-01-01 00:00:00', archived: 1 }
      assert.throws (-> way.renameFlow { id: 'boot', name: 'Startup' }, world.deps), { message: 'Flow not found: boot' }
      assert.throws (-> way.renameFlow { id: 'gone', name: 'Startup' }, world.deps), { message: 'Flow not found: gone' }
      assert.deepEqual [nameOf(db, BOOT), nameOf(db, 'gone')], ['Server boot path', 'Archived']

  'No id given': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2020-01-01 00:00:00' }
      assert.throws (-> way.renameFlow { name: '' }, world.deps), { message: 'rename: missing <flowId> argument' }
      assert.equal nameOf(db, BOOT), 'Server boot path'

  'No new name given': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2020-01-01 00:00:00' }
      assert.throws (-> way.renameFlow { id: BOOT, name: '' }, world.deps), { message: 'rename: missing <newTitle> argument' }
      assert.equal nameOf(db, BOOT), 'Server boot path'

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

# ── Show a flow ──────────────────────────────────────────────────────────

# "Server boot path", with one step at src/server.ts line 5, titled "Boot".
withBootFlow = (body) ->
  withDatabase (world, db) ->
    addFlow db, { id: BOOT, name: 'Server boot path', description: 'Auto-created flow for match', updated_at: '2026-11-26 14:58:21' }
    addCodeStep db, BOOT, 0, { title: 'Boot' }
    body world, db

scenarios 'Show a flow',
  'Show by id': ->
    withBootFlow (world, db) ->
      assert.equal shownName(world, BOOT), 'Server boot path'
      # A word that is one flow's id picks it, though a newer name holds the word.
      addFlow db, { id: 'boot', name: 'Short id', updated_at: '2026-01-01 00:00:00' }
      assert.equal shownName(world, 'boot'), 'Short id'

  'Show by part of the name': ->
    withBootFlow (world, db) ->
      assert.equal shownName(world, 'boot'), 'Server boot path'
      assert.equal shownName(world, 'BOOT'), 'Server boot path'
      addFlow db, { id: 'newer', name: 'Reboot loop', updated_at: '2026-11-27 08:00:00' }
      addFlow db, { id: 'older', name: 'Boot notes', updated_at: '2026-11-20 08:00:00' }
      assert.equal shownName(world, 'boot'), 'Reboot loop'

  'No flow matches': ->
    withBootFlow (world, db) ->
      assert.throws (-> way.showFlow { flow: 'zzz' }, world.deps), { message: 'No flow found matching "zzz"' }
      addFlow db, { id: 'gone', name: 'Archived zzz', updated_at: '2026-11-27 08:00:00', archived: 1 }
      assert.throws (-> way.showFlow { flow: 'zzz' }, world.deps), { message: 'No flow found matching "zzz"' }
      assert.throws (-> way.showFlow { flow: 'gone' }, world.deps), { message: 'No flow found matching "gone"' }

  'No flow named': ->
    withBootFlow (world) ->
      assert.throws (-> way.showFlow {}, world.deps), { message: 'show: missing <flowId> argument' }

  'Render with glow': ->
    withBootFlow (world) ->
      fake = fakeRun ['glow', 'bat']
      result = way.showFlow { flow: 'Server boot' }, world.depsWith { run: fake.run }
      assert.deepEqual result, {}
      assert.equal fake.calls.length, 1
      [glow] = fake.calls
      assert.deepEqual [glow.command, glow.args], ['glow', ['-']]
      assert.match glow.input, /^# Server boot path\n/
      assert.match glow.input, /\n## Boot\n/
      assert.match glow.input, /\nsrc\/server\.ts \+5\n```typescript\n   4: const before = 1;\n   5: boot\(\);\n/
      assert.ok not glow.input.includes 'github.com'

  'Fall back to bat': ->
    withBootFlow (world) ->
      fake = fakeRun ['bat']
      result = way.showFlow { flow: 'Server boot' }, world.depsWith { run: fake.run }
      assert.deepEqual result, {}
      assert.deepEqual (call.command for call in fake.calls), ['glow', 'bat']
      assert.deepEqual fake.calls[1].args, ['-l', 'md', '--style=plain', '--paging=never', '--wrap=never']
      assert.equal fake.calls[1].input, fake.calls[0].input

  'Fall back to the built-in renderer': ->
    withBootFlow (world) ->
      fake = fakeRun []
      result = way.showFlow { flow: 'Server boot' }, world.depsWith { run: fake.run }
      assert.equal result.stderr, undefined
      assert.match result.stdout, /Server boot path/
      assert.match result.stdout, /Boot/
      assert.ok result.stdout.endsWith '\n'
      # Drawn, not passed through: the Markdown heading marks are restyled.
      assert.notEqual result.stdout, "#{fake.calls[0].input}\n"

  'Fall back to plain Markdown': ->
    withBootFlow (world) ->
      fake = fakeRun []
      broken = -> throw new Error 'no renderer'
      result = way.showFlow { flow: 'Server boot' }, world.depsWith { run: fake.run, renderer: broken }
      assert.equal result.stderr, '[render] in-process renderer failed (no renderer); falling back to raw output.\n'
      assert.equal result.stdout, "#{fake.calls[0].input}\n"

  'Print the stored rows with --json': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'Server boot path', updated_at: '2026-11-26 14:58:21' }
      addCodeStep db, BOOT, 0, {}
      addCodeStep db, BOOT, 1, { title: 'Boot', body: 'Why it matters.' }
      { stdout } = way.showFlow { flow: 'Server boot', json: yes }, world.deps
      shown = JSON.parse stdout
      assert.equal stdout, JSON.stringify(shown, null, 2) + '\n'
      assert.deepEqual Object.keys(shown), ['flow', 'matches']
      assert.equal shown.flow.updated_at, '2026-11-26 14:58:21'
      assert.equal Object.keys(shown.flow)[0], 'name'
      [plain, noted] = shown.matches
      assert.deepEqual Object.keys(plain),
        ['flow_match_id', 'flows_id', 'matches_id', 'order_index', 'content_kind', 'content_id', 'updated_at', 'match']
      assert.deepEqual [plain.order_index, noted.order_index], [0, 1]
      assert.strictEqual plain.match.line_no, 5
      assert.ok path.isAbsolute plain.match.file_path
      assert.equal typeof plain.match.grep_meta, 'string'
      assert.equal JSON.parse(plain.match.grep_meta).language, 'typescript'
      assert.deepEqual [noted.step_content.title, noted.step_content.body], ['Boot', 'Why it matters.']
      assert.equal noted.content_kind, 'note'

  'Print a field summary with --raw': ->
    withDatabase (world, db) ->
      addFlow db, { id: BOOT, name: 'Server boot path', description: 'Auto-created flow for match', updated_at: '2026-11-26 14:58:21' }
      addCodeStep db, BOOT, 0, {}
      addCodeStep db, BOOT, 1, { title: 'Boot' }
      assert.equal way.showFlow({ flow: 'Server boot', raw: yes }, world.deps).stdout, """
        # Server boot path
          id: #{BOOT}
          description: Auto-created flow for match
          updated_at: 2026-11-26 14:58:21

        Steps (2):
          1. [match] /work/demo/src/server.ts:5
          2. [note] Boot

      """
      addFlow db, { id: 'bare', name: 'Bare', updated_at: '2026-11-26 15:00:00' }
      addCodeStep db, 'bare', 0, { body: 'A note with no title.' }
      bare = way.showFlow({ flow: 'bare', raw: yes }, world.deps).stdout
      assert.ok not bare.includes 'description:'
      assert.match bare, /\n  1\. \[note\] \(untitled\)\n$/

  '--json wins over --raw': ->
    withBootFlow (world) ->
      both = way.showFlow { flow: 'Server boot', json: yes, raw: yes }, world.deps
      assert.deepEqual both, way.showFlow { flow: 'Server boot', json: yes }, world.deps
      assert.equal JSON.parse(both.stdout).flow.name, 'Server boot path'

# ── Sync flows ───────────────────────────────────────────────────────────

scenarios 'Sync flows',
  'Sync is not built yet': ->
    result = way.syncFlows()
    assert.match result.stderr, /^sync is not yet implemented.*\n$/
    assert.equal result.stderr.trimEnd().split('\n').length, 1
    assert.equal result.stdout, undefined
    assert.equal result.code, 2
