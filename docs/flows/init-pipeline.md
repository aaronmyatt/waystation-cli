# init-pipeline

> Auto-created flow for match

## [Nine stages](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L775)

`way init` is safe to run at any time. The order is why: back up, check sqlite3, and only then open anything.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L775)
```text
   775: setUpDatabase = (input, deps) ->
   776:   ctx = runStages {}, deps, [
   777:     resolvePaths
   778:     ensureStorageDir
   779:     createTimestampedBackup
   780:     cleanupOldBackups
   781:     ensureSqlite3Available
   782:     openAndApplySchema
   783:     ensureLocalOnlyColumn
   784:     ensureSyncedAtColumn
   785:     cleanupOrphanedFlowMatches
   786:   ]
   787:   { stdout: "Initialised at #{ctx.dbPath}\n" }
```


## [Where the database lives](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L794)

Under HOME unless `--db` says otherwise. With neither, there is nowhere to put it, and that is the one error here.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L794)
```text
   794: resolvePaths = (ctx, deps) ->
   795:   home = deps.env.HOME ? deps.env.USERPROFILE
   796:   if not home and not deps.dbPath
   797:     throw new Error 'Cannot resolve database path: $HOME is unset and no dbPath given.'
   798:   storageDir = if home then path.join home, '.waystation' else deps.cwd
   799:   { ctx..., storageDir, dbPath: deps.dbPath ? path.join storageDir, 'way.db' }
```


## [The folder is always made](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L804)

Even when `--db` points elsewhere. Old backups are looked for in this folder.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L804)
```text
   804: ensureStorageDir = (ctx) ->
   805:   fs.mkdirSync ctx.storageDir, { recursive: yes }
   806:   ctx
```


## [Copy before touching](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L816)

A database that is already there is copied beside itself first. The number in the name is the time of the copy.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L816)
```text
   816: createTimestampedBackup = (ctx, deps) ->
   817:   return { ctx..., backupPath: null } unless fs.existsSync ctx.dbPath
   818:   backupPath = ctx.dbPath.replace /\.db$/, "-backup-#{deps.now().getTime()}.db"
   819:   fs.copyFileSync ctx.dbPath, backupPath
   820:   deps.log.log "[init] Backup created: #{backupPath}"
   821:   { ctx..., backupPath }
```


## [Keep the ten newest](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L826)

Ranked by the number in the name. A failure here is logged and never stops the set-up.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L826)
```text
   826: cleanupOldBackups = (ctx, deps) ->
   827:   try
   828:     backups = []
   829:     for name in fs.readdirSync ctx.storageDir
   830:       found = /-backup-(\d+)\.db$/.exec name
   831:       backups.push { name, time: parseInt found[1], 10 } if found
   832:     backups.sort (a, b) -> b.time - a.time
   833:     removeBackup ctx.storageDir, backup.name, deps for backup in backups[MAX_BACKUPS_TO_RETAIN..]
   834:   catch err
   835:     deps.log.warn "[init] Backup cleanup skipped: #{err}"
   836:   ctx
```


## [Fail with a way out](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L875)

Without the `sqlite3` program nothing below can work. The error says how to install it on each system.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L875)
```text
   875: ensureSqlite3Available = (ctx, deps) ->
   876:   installed = deps.checkSqlite()
   877:   unless installed.available
   878:     throw new Error 'sqlite3 CLI not found on PATH. Install it (macOS: `brew install sqlite`, ' +
   879:       'Ubuntu/Debian: `sudo apt install sqlite3`, Fedora: `sudo dnf install sqlite`, ' +
   880:       'Arch: `sudo pacman -S sqlite`, Windows: https://sqlite.org/download.html) and re-run.'
   881:   { ctx..., sqliteVersion: installed.version }
```


## [Open, then the schema](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L886)

Every statement in `schema.sql` is `IF NOT EXISTS`, so running it again changes nothing.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L886)
```text
   886: openAndApplySchema = (ctx, deps) ->
   887:   db = deps.open ctx.dbPath, deps.log
   888:   db.applySchema deps.schemaPath
   889:   { ctx..., db }
```


## [Columns added later](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L850)

`CREATE TABLE IF NOT EXISTS` leaves an old table alone. A column that joined the schema later is added here, once.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L850)
```text
   850: addFlowsColumnIfMissing = (ctx, deps, column, definition) ->
   851:   rows = ctx.db.query "SELECT COUNT(*) AS count FROM pragma_table_info('flows') WHERE name='#{column}'"
   852:   if rows[0]?.count is 0
   853:     deps.log.log "[init] Adding #{column} column to flows"
   854:     ctx.db.run "ALTER TABLE flows ADD COLUMN #{column} #{definition}"
   855:   ctx
```


## [Steps left pointing at nothing](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L864)

Old sync could leave a step whose match was rejected. Those are removed; a note, which has no match, is kept.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L864)
```text
   864: cleanupOrphanedFlowMatches = (ctx) ->
   865:   ctx.db.run """
   866:     DELETE FROM flow_matches
   867:     WHERE matches_id IS NOT NULL
   868:       AND matches_id NOT IN (SELECT id FROM matches)
   869:   """
   870:   ctx
```


## [What -v prints](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L869)

The stages and the driver speak through `deps.log`. It is silent unless `-v` was given.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L869)
```text
   869:   'Narrate the steps with -v': ->
   870:     withWorld (world) ->
   871:       way.setUpDatabase {}, world.deps
   872:       logger = recordingLogger()
   873:       result = way.setUpDatabase {}, world.depsWith { log: logger }
   874:       backup = path.join path.dirname(world.dbPath), "way-backup-#{world.deps.now().getTime()}.db"
   875:       assert.deepEqual logger.lines, [
   876:         "[init] Backup created: #{backup}"
   877:         '[sqlite] Initialised with WAL mode'
   878:         "[sqlite] Applying schema from file: #{world.deps.schemaPath}"
   879:         '[sqlite] Schema applied successfully'
```

