# scenario-test-world

> Auto-created flow for match

## [deps, for a test](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L36)

The same shape as `liveDeps` at the edge: a scratch HOME, a fixed clock, the real driver. `overrides` swaps any of them.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L36)
```text
   36: makeDeps = (home, overrides = {}) ->
   37:   {
   38:     env: { HOME: home, PATH: process.env.PATH }
   39:     cwd: home
   40:     dbPath: undefined
   41:     schemaPath: path.join REPO, 'schema.sql'
   42:     log: SILENT
   43:     now: -> new Date '2026-01-02T03:04:05.678Z'
   44:     run: cli.runCommand
   45:     open: sqlite.openDatabase
   46:     checkSqlite: sqlite.checkSqlite3Available
   47:     overrides...
   48:   }
```


## [A scratch world](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L57)

A folder made for one test and removed after it. Its real path is used, because git reports real paths.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L57)
```text
   57: withWorld = (body) ->
   58:   # realpath: on macOS the temp folder is reached through a symlink.
   59:   home = fs.realpathSync fs.mkdtempSync path.join os.tmpdir(), 'way-test-'
   60:   world =
   61:     home: home
   62:     dbPath: path.join home, '.waystation', 'way.db'
   63:     deps: makeDeps home
   64:     depsWith: (overrides) -> makeDeps home, overrides
   65:     write: (file, text) ->
   66:       full = path.join home, file
   67:       fs.mkdirSync path.dirname(full), { recursive: yes }
   68:       fs.writeFileSync full, text
   69:       full
   70:     db: -> sqlite.openDatabase path.join home, '.waystation', 'way.db'
   71:   try
   72:     body world
   73:   finally
   74:     fs.rmSync home, { recursive: yes, force: yes }
```


## [Given a database](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L34)

Most scenarios start here: `way init` has been run, and the test may put rows in directly.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L34)
```text
   34: withDatabase = (body) ->
   35:   withWorld (world) ->
   36:     way.setUpDatabase {}, world.deps
   37:     body world, world.db()
```


## [Given a step](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L56)

Rows written as `way add` writes them, so a show or export test does not depend on the add story.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L56)
```text
   56: addCodeStep = (db, flowId, index, step) ->
   57:   matchId = "#{flowId}-match-#{index}"
   58:   meta = step.meta ? {
   59:     context_lines: step.lines ? ['const before = 1;', 'boot();', 'const after = 2;']
   60:     context_start_line: (step.line ? 5) - 1
   61:     matched_index_in_context: 1
   62:     language: step.language ? 'typescript'
   63:   }
   64:   db.run """
   65:     INSERT INTO matches (id, line, file_path, repo_relative_file_path, file_name, line_no,
   66:                          grep_meta, git_repo_root, git_commit_sha, git_branch)
   67:     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
   68:   """, [
   69:     matchId, step.text ? "boot(); // #{flowId} #{index}", step.file ? '/work/demo/src/server.ts', step.relative ? 'src/server.ts',
   70:     'server.ts', step.line ? 5, (if meta then JSON.stringify meta else null),
   71:     step.repo ? 'acme/demo', step.sha ? 'abc1234', step.branch ? 'main'
   72:   ]
   73:   noted = step.title? or step.body?
   74:   if noted
   75:     db.run 'INSERT INTO step_contents (id, kind, title, body) VALUES (?, ?, ?, ?)',
   76:       ["#{flowId}-content-#{index}", 'note', step.title ? null, step.body ? null]
   77:   db.run """
   78:     INSERT INTO flow_matches (id, flows_id, matches_id, order_index, content_kind, content_id, archived)
   79:     VALUES (?, ?, ?, ?, ?, ?, 0)
   80:   """, [
   81:     "#{flowId}-step-#{index}", flowId, matchId, index
   82:     (if noted then 'note' else 'match'), (if noted then "#{flowId}-content-#{index}" else matchId)
   83:   ]
   84:   return
```


## [A stand-in for programs](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L96)

Decides which of glow and bat "work", and keeps every call so a test can read what was piped in.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L96)
```text
   96: fakeRun = (working = []) ->
   97:   calls = []
   98:   run = (command, args, options = {}) ->
   99:     calls.push { command, args, input: options.input }
   100:     { ok: command in working, stdout: '', stderr: '' }
   101:   { calls, run }
```


## [git, from a table](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L138)

Answers to git and gh, written down. No test asks GitHub anything.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L138)
```text
   138: scriptedGit = (answers) ->
   139:   calls = []
   140:   run = (command, args) ->
   141:     asked = "#{command} #{args.join ' '}"
   142:     calls.push asked
   143:     if asked of answers then { ok: yes, stdout: "#{answers[asked]}\n", stderr: '' } else { ok: no, stdout: '', stderr: '' }
   144:   { calls, run }
```


## [The real program](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L77)

Stories done at the edge are tested by running `bin/way` and reading what it prints and how it exits.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/world.coffee#L77)
```text
   77: runWay = (args, options = {}) ->
   78:   result = spawnSync process.execPath, [WAY, args...],
   79:     cwd: options.cwd
   80:     env: { PATH: process.env.PATH, NO_COLOR: '1', (options.env ? {})... }
   81:     encoding: 'utf8'
   82:     input: options.input ? ''
   83:   throw result.error if result.error
   84:   { code: result.status, stdout: result.stdout, stderr: result.stderr }
```


## [Registered by name](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L259)

A `@todo` scenario shows as a todo. A scenario with no test fails the run.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L259)
```text
   259: scenarios = (featureName, tests, options = {}) ->
   260:   movingIn = options.movingIn ? STORIES_STILL_MOVING_IN
   261:   feature = (options.features ? loadFeatures()).find (candidate) -> candidate.name is featureName
   262:   throw new Error "No capability has \"Feature: #{featureName}\"" unless feature
   263:   known = (scenario.name for scenario in feature.scenarios)
   264:   describe feature.name, ->
   265:     for scenario in feature.scenarios
   266:       do (scenario) ->
   267:         test = tests[scenario.name]
   268:         if '@todo' in scenario.tags or (not test and movingIn)
   269:           it.todo scenario.name
   270:         else if test
   271:           it scenario.name, test
   272:         else
   273:           it scenario.name, -> assert.fail "Scenario \"#{scenario.name}\" has no test"
   274:     for name of tests when name not in known
   275:       do (name) ->
   276:         it name, -> assert.fail "\"#{name}\" names no scenario of \"Feature: #{featureName}\""
   277:     return
   278:   return
```

