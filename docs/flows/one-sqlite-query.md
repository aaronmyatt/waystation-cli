# one-sqlite-query

> Auto-created flow for match

## [Which file](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L128)

The same place the VS Code extension keeps it. A story opens the database only after checking its own arguments.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L128)
```text
   128: defaultDbPath = (env) ->
   129:   home = env.HOME ? env.USERPROFILE
   130:   throw new Error 'Cannot resolve default DB path: $HOME is unset. Pass --db <path>.' unless home
   131:   path.join home, '.waystation', 'way.db'
   132: 
   133: # Open the database a command works on. A story calls this only once it has
   134: # checked its own arguments, so a mistyped command never touches the file.
   135: openDb = (deps) -> deps.open deps.dbPath ? defaultDbPath deps.env
```


## [Opening is two PRAGMAs](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L125)

No connection is held: each statement is its own `sqlite3` process. Opening returns plain functions that close over the path, so the driver has no state.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L125)
```text
   125: openDatabase = (dbPath, logger = SILENT) ->
   126:   query = (sql, params = []) -> withRetry logger, -> queryOnce dbPath, sql, params, logger
   127:   db =
   128:     path: dbPath
   129:     query: query
   130:     get: (sql, params = []) -> query(sql, params)[0]
   131:     run: (sql, params = []) ->
   132:       query sql, params
   133:       return
   134:     applySchema: (file) ->
   135:       logger.log "[sqlite] Applying schema from file: #{file}"
   136:       { stderr, code } = runSqlite [dbPath], fs.readFileSync file, 'utf8'
   137:       throw new Error "Schema apply failed (exit #{code}): #{stderr.trim()}" unless code is 0
   138:       if stderr.trim() and not stderr.includes 'Parse error'
   139:         logger.warn '[sqlite] Schema warning:', stderr.trim()
   140:       logger.log '[sqlite] Schema applied successfully'
   141:       return
   142:   query 'PRAGMA journal_mode=WAL'
   143:   query 'PRAGMA busy_timeout=5000'
   144:   logger.log '[sqlite] Initialised with WAL mode'
   145:   db
```


## [sqlite3 takes no parameters](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L56)

So `?` is swapped for a quoted value here. One pass over the SQL: a `?` inside a value that has gone in is never taken for a placeholder.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L56)
```text
   56: bindParameters = (sql, params = []) ->
   57:   return sql unless params.length
   58:   used = 0
   59:   bound = sql.replace /\?/g, ->
   60:     if used >= params.length
   61:       throw new Error "SQL has more placeholders (?) than provided parameters (#{params.length})"
   62:     sqlLiteral params[used++]
   63:   if used < params.length
   64:     throw new Error "Provided #{params.length} parameters but SQL only has #{used} placeholders (?)"
   65:   bound
```


## [One value as SQL](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L47)

Numbers bare, NULL for nothing, and text with each quote doubled. This is the one place user text meets SQL.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L47)
```text
   47: sqlLiteral = (value) ->
   48:   switch
   49:     when not value? then 'NULL'
   50:     when typeof value is 'number' then value.toString()
   51:     when typeof value is 'boolean' then (if value then '1' else '0')
   52:     else "'#{String(value).replace /'/g, "''"}'"
```


## [SQL goes in on stdin](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L70)

The old driver wrote each statement to a temp file and left its folder behind. Stdin needs no file and no shell.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L70)
```text
   70: runSqlite = (args, sql) ->
   71:   result = spawnSync 'sqlite3', args, { input: sql, encoding: 'utf8', maxBuffer: MAX_BUFFER_BYTES }
   72:   if result.error?.code is 'ENOBUFS'
   73:     throw new Error 'sqlite3 error: the output passed the 10 MiB limit'
   74:   if result.error
   75:     throw new Error "sqlite3 error: could not run sqlite3 (#{result.error.code ? result.error.message})"
   76:   { stdout: result.stdout, stderr: result.stderr, code: result.status }
```


## [JSON rows come back](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L80)

`sqlite3 -json` prints an array of rows. A statement that returns nothing prints nothing, which is `[]`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L80)
```text
   80: queryOnce = (dbPath, sql, params, logger) ->
   81:   { stdout, stderr, code } = runSqlite ['-json', dbPath], bindParameters sql, params
   82:   if stderr.trim()
   83:     throw new Error "sqlite3 error (exit #{code}): #{stderr.trim()}" unless code is 0
   84:     logger.warn '[sqlite] Warning:', stderr.trim()
   85:   return [] unless stdout.trim()
   86:   try
   87:     JSON.parse stdout
   88:   catch err
   89:     logger.error '[sqlite] Failed to parse JSON output:', stdout
   90:     throw new Error "Failed to parse SQLite JSON output: #{err}"
```


## [Busy? Wait and try again](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L100)

The extension may be writing the same file. Three tries, 100, 200 then 400 ms apart; any other error goes straight up.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/sqlite.coffee#L100)
```text
   100: withRetry = (logger, operation) ->
   101:   failure = null
   102:   for attempt in [0...MAX_ATTEMPTS]
   103:     try
   104:       return operation()
   105:     catch err
   106:       failure = err
   107:       throw err unless isBusy String err.message
   108:       backoff = 2 ** attempt * 100
   109:       logger.warn "[sqlite] Database busy, retrying in #{backoff}ms (attempt #{attempt + 1}/#{MAX_ATTEMPTS})"
   110:       sleep backoff
   111:   throw failure
```


## [It reads the old build's rows](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/sqlite.test.coffee#L137)

A database rebuilt from the recorded session, read back row for row.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/sqlite.test.coffee#L137)
```text
   137:   it 'reads a database the Deno build wrote', ->
   138:     withTempDir (dir) ->
   139:       file = path.join dir, 'way.db'
   140:       rows = JSON.parse fs.readFileSync path.join(golden.GOLDEN, 'session.json'), 'utf8'
   141:       golden.restoreRows file, rows
   142:       db = openDatabase file
   143:       assert.deepEqual db.query('SELECT * FROM flows ORDER BY rowid'), rows.flows
   144:       assert.deepEqual db.query('SELECT * FROM matches ORDER BY rowid'), rows.matches
   145:       range = db.get 'SELECT line FROM matches WHERE file_name = ? AND line_no = ?', ['tool.py', 2]
   146:       assert.match range.line, /héllo — with an em dash/
```

