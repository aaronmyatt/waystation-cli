# golden-session

> Auto-created flow for match

## [A scripted session](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/steps.coffee#L20)

Every command `way` has, as data. It was first run against the Deno build, and what that printed was kept.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/steps.coffee#L20)
```text
   20: WRITE = [
   21:   { name: 'version', args: ['--version'] }
   22:   { name: 'version-short', args: ['-V'] }
   23:   { name: 'help', args: ['--help'] }
   24:   { name: 'no-arguments', args: [] }
   25:   { name: 'unknown-command', args: ['bogus'] }
   26:   { name: 'sync', args: ['sync'], loose: /^sync is not yet implemented\./ }
   27:   { name: 'list-before-init', args: ['list'], loose: /^Error: / }
   28:   { name: 'init', args: ['init'] }
```


## [A sealed sandbox](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L100)

Its own HOME, a fixed time zone, a made-up git repository with fixed dates, and stand-ins for gh, glow and bat. No step touches the network or the real database.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L100)
```text
   100: makeSandbox = ->
   101:   # realpath: on macOS the temp folder is reached through a symlink, and git
   102:   # reports the real path. https://nodejs.org/api/fs.html#fsrealpathsyncpath-options
   103:   root = fs.realpathSync fs.mkdtempSync path.join os.tmpdir(), 'way-golden-'
   104:   dirs = {}
   105:   for name in ['home', 'bin', 'work', 'alt', 'out', 'read']
   106:     dirs[name] = path.join root, name
   107:     fs.mkdirSync dirs[name]
   108:   stubs = { gh: '#!/bin/sh\nexit 1\n', glow: rendererStub('glow'), bat: rendererStub('bat') }
   109:   for name, script of stubs
   110:     fs.writeFileSync path.join(dirs.bin, name), script, { mode: 0o755 }
   111:   env =
   112:     PATH: "#{dirs.bin}:#{process.env.PATH}"
   113:     HOME: dirs.home
   114:     TZ: 'UTC'
   115:     NO_COLOR: '1'
   116:     GIT_CONFIG_GLOBAL: '/dev/null'
   117:     GIT_CONFIG_NOSYSTEM: '1'
   118:     GIT_AUTHOR_NAME: 'Golden'
   119:     GIT_AUTHOR_EMAIL: 'golden@example.com'
   120:     GIT_AUTHOR_DATE: '2026-01-01T00:00:00Z'
   121:     GIT_COMMITTER_NAME: 'Golden'
   122:     GIT_COMMITTER_EMAIL: 'golden@example.com'
   123:     GIT_COMMITTER_DATE: '2026-01-01T00:00:00Z'
   124:   demo = path.join dirs.work, 'demo'
   125:   for file, text of FIXTURE_FILES
   126:     fs.mkdirSync path.dirname(path.join demo, file), { recursive: yes }
   127:     fs.writeFileSync path.join(demo, file), text
   128:   run 'git', ['init', '-q', '-b', 'main'], { cwd: demo, env }
   129:   run 'git', ['add', '.'], { cwd: demo, env }
   130:   run 'git', ['commit', '-q', '-m', 'Fixture'], { cwd: demo, env }
   131:   run 'git', ['remote', 'add', 'origin', 'git@github.com:acme/demo.git'], { cwd: demo, env }
   132:   fs.mkdirSync path.join dirs.work, 'loose'
   133:   fs.writeFileSync path.join(dirs.work, 'loose', 'outside.rb'), "puts 'outside any repo'\n"
   134:   { root, dirs, demo, env, vars: { ROOT: root } }
```


## [Ids and times are swapped out](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L147)

They differ on every run. Ids are numbered in the order they first appear and keep their shape, so output that is cut by shape still fits.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L147)
```text
   147: makeNormaliser = (sandbox) ->
   148:   uuids = new Map
   149:   hashes = new Map
   150:   numberOf = (seen, found, width) ->
   151:     seen.set found, seen.size + 1 unless seen.has found
   152:     String(seen.get found).padStart width, '0'
   153:   fakeUuid = (found) -> "00000000-0000-4000-8000-#{numberOf uuids, found, 12}"
   154:   fakeHash = (found) -> numberOf hashes, found, 32
   155:   fakeSha = 'c0ffee'.padEnd 40, '0'
   156:   ids = (text) ->
   157:     text
   158:       .replaceAll sandbox.root, '/golden'
   159:       .replaceAll REPO, '<repo>'
   160:       .replace SHA, fakeSha
   161:       .replace UUID, fakeUuid
   162:       .replace HASH, fakeHash
   163:   times = (text) ->
   164:     text
   165:       .replace /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z/g, '<iso>'
   166:       .replace /\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/g, '<time>'
   167:       .replace /-backup-\d+/g, '-backup-<ms>'
   168:   { ids, times, all: (text) -> times ids text }
```


## [The write half](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L246)

After the session, the whole database is saved as `session.json`. The rows are compared too: they hold what the transcripts never print.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L246)
```text
   246: runWrite = (sandbox, steps) ->
   247:   results = runSteps sandbox, steps
   248:   db = path.join sandbox.dirs.home, '.waystation', 'way.db'
   249:   # Kept for the contract checks, which need the rows exactly as written.
   250:   rawRows = readRows db
   251:   sqlite db, fs.readFileSync path.join(GOLDEN, 'extra.sql'), 'utf8'
   252:   rows = JSON.parse makeNormaliser(sandbox).ids JSON.stringify readRows db
   253:   { results, rows, rawRows }
```


## [Rows `way` cannot make](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/extra.sql#L89)

Older stored shapes, an archived flow, odd timestamps. And every time set from a row's place, so recording twice gives the same file.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/extra.sql#L89)
```sql
   86:   ('flow-no-time', 'no timestamp', NULL, 0, 0),
   87:   ('flow-odd-time', 'odd timestamp', NULL, 0, 0);
   88: 
   89: -- ── Fixed timestamps ─────────────────────────────────────────────────────
   90: -- Every row gets a time worked out from its place in the table, so order
   91: -- by `updated_at` is the same on every run.
   92: 
```


## [Rebuilt from plain INSERTs](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L217)

Not from `.dump` output, which changes between sqlite3 versions.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L217)
```text
   217: restoreRows = (db, rows) ->
   218:   sqlite db, fs.readFileSync path.join(REPO, 'schema.sql'), 'utf8'
   219:   statements = ['BEGIN;']
   220:   for table in TABLES
   221:     for row in rows[table]
   222:       columns = Object.keys row
   223:       values = (sqlValue row[column] for column in columns)
   224:       statements.push "INSERT INTO #{table} (#{columns.join ', '}) VALUES (#{values.join ', '});"
   225:   statements.push 'COMMIT;'
   226:   sqlite db, statements.join '\n'
```


## [The read half](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L256)

Against the rebuilt database nothing varies, so list, show and export are compared byte for byte.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/golden.coffee#L256)
```text
   256: runRead = (sandbox, steps, rows) ->
   257:   db = path.join sandbox.dirs.read, 'way.db'
   258:   restoreRows db, rows
   259:   for flow in rows.flows
   260:     sandbox.vars["ID_#{flow.name.toUpperCase().replace /[^A-Z0-9]+/g, '_'}"] = flow.id
   261:   for step in steps
   262:     raw = runStep { step..., cwd: step.cwd ? '$ROOT' }, sandbox, ['--db', db]
   263:     clean = (text) -> text?.replaceAll(sandbox.root, '/golden').replaceAll REPO, '<repo>'
   264:     { name: step.name, echo: echo(step), raw, code: raw.code, stdout: clean(raw.stdout), stderr: clean(raw.stderr), file: clean(raw.file) }
```


## [One step, compared](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L30)

Exit status, stdout, stderr. Where the words come from the runtime or sqlite3, only a pattern is held.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L30)
```text
   30: compareStep = (step, actual, recorded) ->
   31:   assert.ok recorded, "no recording for step \"#{step.name}\"; record it with GOLDEN_RECORD=1"
   32:   assert.equal actual.code, recorded.code, "exit status of: #{actual.echo}"
   33:   assert.equal actual.stdout, recorded.stdout, "stdout of: #{actual.echo}"
   34:   if step.loose
   35:     assert.match actual.stderr, step.loose
   36:     assert.match recorded.stderr, step.loose
   37:   else
   38:     assert.equal actual.stderr, recorded.stderr, "stderr of: #{actual.echo}"
   39:   assert.equal actual.file, recorded.file, "file written by: #{actual.echo}" if step.file
```


## [The contract, un-normalised](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L83)

What skills and scripts cut out of the output is checked on the real output.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L83)
```text
   83:     describe 'the contract with other programs', ->
   84:       raw = {}
   85:       raw[result.name] = result.raw for result in write.results
```

