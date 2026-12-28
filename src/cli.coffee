# ──────────────────────────────────────────────────────────────────────────
# The edge: `way`'s command line.
#
# This file reads the arguments, hands them to one story in src/big.coffee,
# prints what the story returns and sets the exit status. It holds no rules
# about flows. It is also the dispatcher every story runs through, and the
# place the outside world is gathered into `deps`.
#
# The story "Use way from the terminal" is done here; its section in the big
# file points at this file.
#
#   way <command> [options]
#
# A story returns { stdout, stderr, code }, each optional: text to write as
# it is, and the exit status (0 when left out). A story that fails throws,
# and the failure is printed as one line: `Error: <message>`.
#
# References:
#   • util.parseArgs:        https://nodejs.org/api/util.html#utilparseargsconfig
#   • process.exitCode:      https://nodejs.org/api/process.html#processexitcode_1
#   • spawnSync:             https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
# ──────────────────────────────────────────────────────────────────────────

path = require 'node:path'
{ spawnSync } = require 'node:child_process'
{ parseArgs } = require 'node:util'
way = require './big'
sqlite = require './sqlite'

# A heredoc drops its last line break, so the blank line the usage ends
# with is put back by hand.
USAGE = '''
  way — waystation CLI

  USAGE
    way <command> [options]

  COMMANDS
    init                                Initialise the local SQLite database.
    list   [--json] [--plain]           Print all flows.
    show   <flowId>                     Render the flow via glow/bat/marked-terminal.
           [--raw] [--json]               --raw: structured fields; --json: aggregate JSON.
    export <flowId> [--out FILE]        Render a flow as Markdown to stdout/file.
           [--frontmatter]                Include YAML+JSON frontmatter block.
           [--no-export-links]            Suppress GitHub permalinks.
           [--pretty]                     Pipe through glow/bat/marked-terminal (no --out).
           [--json]                       Render-ready JSON instead of Markdown: steps
                                          flattened, code context unpacked, notes parsed.
    add    <path>:<line>[:<endLine>]    Capture a line as a new step.
           [--flow ID] [--local-only]
           [--title STR] [--desc STR]     Attach a heading & description.
    rename <flowId> <newTitle>          Give a flow a meaningful name.
    sync                                (not yet implemented)

  GLOBAL OPTIONS
    --db   <path>     Use a non-default database file.
    -v, --verbose     Echo internal log lines.
    -V, --version     Print version and exit.
    -h, --help        Show this help.
''' + '\n'

# Every option, for every command. They are read once, wherever they stand
# on the line. An option that is not here, or a text option with no value
# after it, is an error.
OPTIONS =
  help: { type: 'boolean', short: 'h' }
  verbose: { type: 'boolean', short: 'v' }
  version: { type: 'boolean', short: 'V' }
  db: { type: 'string' }
  json: { type: 'boolean' }
  plain: { type: 'boolean' }
  raw: { type: 'boolean' }
  pretty: { type: 'boolean' }
  frontmatter: { type: 'boolean' }
  # On unless `--no-export-links` is given (see `allowNegative` below).
  'export-links': { type: 'boolean', default: yes }
  out: { type: 'string' }
  flow: { type: 'string' }
  'local-only': { type: 'boolean' }
  title: { type: 'string' }
  desc: { type: 'string' }

SILENT = { log: (->), warn: (->), error: (->) }
LOUD = { log: console.log, warn: console.warn, error: console.error }

# ── The outside world ────────────────────────────────────────────────────

# Run a program and wait for it. Never throws: a program that is missing,
# fails, or runs past `timeout` gives { ok: no }.
#
#   options.cwd       where to run it
#   options.input     text for its stdin
#   options.timeout   milliseconds before it is killed
#   options.inherit   let it write straight to this terminal
runCommand = (command, args, options = {}) ->
  result = spawnSync command, args,
    cwd: options.cwd
    input: options.input
    timeout: options.timeout
    killSignal: 'SIGKILL'
    encoding: 'utf8'
    maxBuffer: 64 * 1024 * 1024
    stdio: if options.inherit then ['pipe', 'inherit', 'inherit'] else 'pipe'
  return { ok: no, stdout: '', stderr: '' } if result.error
  { ok: result.status is 0, stdout: result.stdout ? '', stderr: result.stderr ? '' }

# Everything a story needs from outside itself, as plain values. A test
# passes its own in place of any of them.
liveDeps = (values) ->
  env: process.env
  cwd: process.cwd()
  dbPath: values.db
  schemaPath: path.join __dirname, '..', 'schema.sql'
  log: if values.verbose then LOUD else SILENT
  now: -> new Date
  run: runCommand
  open: sqlite.openDatabase
  checkSqlite: sqlite.checkSqlite3Available

# ── The dispatcher ───────────────────────────────────────────────────────

# Hand the command to its story. Returns the story's result, or undefined
# for a command nobody knows.
dispatch = (command, rest, values, deps) ->
  switch command
    when 'init' then way.setUpDatabase {}, deps
    when 'list' then way.listFlows { json: values.json, plain: values.plain }, deps
    when 'show' then way.showFlow { flow: rest[0], json: values.json, raw: values.raw }, deps
    when 'export'
      way.exportFlow {
        flow: rest[0]
        out: values.out
        frontmatter: values.frontmatter
        exportLinks: values['export-links']
        pretty: values.pretty
        json: values.json
      }, deps
    when 'add'
      way.addWaypoint {
        spec: rest[0]
        flow: values.flow
        localOnly: values['local-only']
        title: values.title
        desc: values.desc
      }, deps
    when 'rename' then way.renameFlow { id: rest[0], name: rest[1..].join ' ' }, deps
    when 'sync' then way.syncFlows {}, deps
    else undefined

# Write a story's result and set the exit status. The status is set, never
# forced with `process.exit`: that can cut off output still on its way to a
# pipe.
emit = (result = {}) ->
  process.stderr.write result.stderr if result.stderr
  process.stdout.write result.stdout if result.stdout
  process.exitCode = result.code ? 0
  return

fail = (err, verbose) ->
  console.error "Error: #{err?.message ? err}"
  console.error err.stack if verbose and err?.stack
  process.exitCode = 1
  return

main = (argv = process.argv[2..]) ->
  try
    { values, positionals } = parseArgs { args: argv, options: OPTIONS, allowPositionals: yes, allowNegative: yes }
  catch err
    return fail err, argv.includes('-v') or argv.includes('--verbose')
  return emit { stdout: "#{require('../package.json').version ? 'unknown'}\n" } if values.version
  if values.help or not positionals.length
    return emit { stdout: "#{USAGE}\n", code: if values.help then 0 else 1 }
  [command, rest...] = positionals
  try
    result = dispatch command, rest, values, liveDeps values
    return emit result if result
    emit { stderr: "Unknown command: #{command}\n\n", stdout: "#{USAGE}\n", code: 1 }
  catch err
    fail err, values.verbose

module.exports = { main, dispatch, liveDeps, runCommand, USAGE, OPTIONS }

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# cli = require './src/cli'
#
# # 1. Run a program; a missing one does not throw
# cli.runCommand 'git', ['--version']              # → { ok: true, stdout: 'git version …\n', stderr: '' }
# cli.runCommand 'no-such-program', []             # → { ok: false, stdout: '', stderr: '' }
#
# # 2. The whole command line, as `bin/way` calls it
# cli.main ['--version']                           # prints 0.0.1
# cli.main ['sync']                                # prints the not-built line; exit status 2
