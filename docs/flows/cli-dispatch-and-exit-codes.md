# cli-dispatch-and-exit-codes

> Auto-created flow for match

## [The launcher](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/bin/way#L5)

Two lines. The compiler's require hook lets the `.coffee` files run as they are, so there is no build step and nothing to go stale.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/bin/way#L5)
```text
   5: require('coffeescript/register');
   6: require('../src/cli.coffee').main();
```


## [One option table](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L65)

Every option for every command, read once wherever it stands on the line. Parsing is strict: an option that is not here is an error, not something quietly dropped.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L65)
```text
   65: OPTIONS =
   66:   help: { type: 'boolean', short: 'h' }
   67:   verbose: { type: 'boolean', short: 'v' }
   68:   version: { type: 'boolean', short: 'V' }
   69:   db: { type: 'string' }
   70:   json: { type: 'boolean' }
   71:   plain: { type: 'boolean' }
   72:   raw: { type: 'boolean' }
   73:   pretty: { type: 'boolean' }
   74:   frontmatter: { type: 'boolean' }
   75:   # On unless `--no-export-links` is given (see `allowNegative` below).
   76:   'export-links': { type: 'boolean', default: yes }
   77:   out: { type: 'string' }
   78:   flow: { type: 'string' }
   79:   'local-only': { type: 'boolean' }
   80:   title: { type: 'string' }
   81:   desc: { type: 'string' }
```


## [main: parse, then decide](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L165)

The order is the behaviour: a bad option fails first, then `--version`, then help or no command, and only then a story runs.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L165)
```text
   165: main = (argv = process.argv[2..]) ->
   166:   try
   167:     { values, positionals } = parseArgs { args: argv, options: OPTIONS, allowPositionals: yes, allowNegative: yes }
   168:   catch err
   169:     return fail err, argv.includes('-v') or argv.includes('--verbose')
   170:   return emit { stdout: "#{require('../package.json').version ? 'unknown'}\n" } if values.version
   171:   if values.help or not positionals.length
   172:     return emit { stdout: "#{USAGE}\n", code: if values.help then 0 else 1 }
   173:   [command, rest...] = positionals
   174:   try
   175:     result = dispatch command, rest, values, liveDeps values
   176:     return emit result if result
   177:     emit { stderr: "Unknown command: #{command}\n\n", stdout: "#{USAGE}\n", code: 1 }
   178:   catch err
   179:     fail err, values.verbose
```


## [The outside world, gathered](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L109)

Everything a story needs from outside itself, as plain values. Stories never read `process.*`; a test passes its own values in place of any of these.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L109)
```text
   109: liveDeps = (values) ->
   110:   env: process.env
   111:   cwd: process.cwd()
   112:   dbPath: values.db
   113:   schemaPath: path.join __dirname, '..', 'schema.sql'
   114:   log: if values.verbose then LOUD else SILENT
   115:   now: -> new Date
   116:   run: runCommand
   117:   open: sqlite.openDatabase
   118:   checkSqlite: sqlite.checkSqlite3Available
```


## [One switch, one story](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L124)

The only place a command word becomes a call into the big file. It maps options to a story's input and holds no rules about flows.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L124)
```text
   124: dispatch = (command, rest, values, deps) ->
   125:   switch command
   126:     when 'init' then way.setUpDatabase {}, deps
   127:     when 'list' then way.listFlows { json: values.json, plain: values.plain }, deps
   128:     when 'show' then way.showFlow { flow: rest[0], json: values.json, raw: values.raw }, deps
   129:     when 'export'
   130:       way.exportFlow {
   131:         flow: rest[0]
   132:         out: values.out
   133:         frontmatter: values.frontmatter
   134:         exportLinks: values['export-links']
   135:         pretty: values.pretty
   136:         json: values.json
   137:       }, deps
   138:     when 'add'
   139:       way.addWaypoint {
   140:         spec: rest[0]
   141:         flow: values.flow
   142:         localOnly: values['local-only']
   143:         title: values.title
   144:         desc: values.desc
   145:       }, deps
   146:     when 'rename' then way.renameFlow { id: rest[0], name: rest[1..].join ' ' }, deps
   147:     when 'sync' then way.syncFlows {}, deps
   148:     else undefined
```


## [A program that never throws](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L95)

git, gh, glow and bat all go through here. A program that is missing, fails, or runs too long gives `{ ok: no }`, because for these a failure is an ordinary answer.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L95)
```text
   95: runCommand = (command, args, options = {}) ->
   96:   result = spawnSync command, args,
   97:     cwd: options.cwd
   98:     input: options.input
   99:     timeout: options.timeout
   100:     killSignal: 'SIGKILL'
   101:     encoding: 'utf8'
   102:     maxBuffer: 64 * 1024 * 1024
   103:     stdio: if options.inherit then ['pipe', 'inherit', 'inherit'] else 'pipe'
   104:   return { ok: no, stdout: '', stderr: '' } if result.error
   105:   { ok: result.status is 0, stdout: result.stdout ? '', stderr: result.stderr ? '' }
```


## [Print, then set the status](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L153)

The exit status is set, never forced. `process.exit` right after a write cuts piped output short at 64 KB on macOS, which would break `way export --json | …`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L153)
```text
   153: emit = (result = {}) ->
   154:   process.stderr.write result.stderr if result.stderr
   155:   process.stdout.write result.stdout if result.stdout
   156:   process.exitCode = result.code ? 0
   157:   return
```


## [One Error line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L159)

Every story fails by throwing. Here that becomes one line, `Error: <message>`, and status 1. `-v` adds the stack.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L159)
```text
   159: fail = (err, verbose) ->
   160:   console.error "Error: #{err?.message ? err}"
   161:   console.error err.stack if verbose and err?.stack
   162:   process.exitCode = 1
   163:   return
```


## [A story sets its own status](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L937)

A story returns `{ stdout, stderr, code }`. Sync is not built, and says so with status 2 so a script can tell that from a real failure.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L937)
```text
   937: # Feature: Sync flows
   938: #
   939: # Sync is not built. The command only says so, and exits with status 2 so a
   940: # script can tell "not built" from a real failure. It never opens the
   941: # database.
   942: 
   943: # Scenario: Sync is not built yet
   944: syncFlows = ->
   945:   stderr: 'sync is not yet implemented. Pushing and pulling flows lands in a follow-up.\n'
   946:   code: 2
```


## [The story that lives at the edge](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L948)

This story has no code in the big file. Its section is a pointer, so a search for the story's name still lands somewhere useful.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L948)
```text
   948: # Feature: Use way from the terminal
   949: #
   950: # Done wholly at the edge: src/cli.coffee. There, `main` reads the command
   951: # line against `OPTIONS`, prints `USAGE` or the version, hands anything else
   952: # to `dispatch`, and `emit` writes the story's result and sets the exit
   953: # status. A story that throws is printed by `fail` as one "Error:" line.
```

