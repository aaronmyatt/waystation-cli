# ──────────────────────────────────────────────────────────────────────────
# Scenario tests for "Use way from the terminal".
#
# That story is done at the edge (src/cli.coffee), so its tests run the real
# program, `bin/way`, and read what it prints and how it exits.
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

assert = require 'node:assert/strict'
{ scenarios } = require './support/features'
fs = require 'node:fs'
path = require 'node:path'
sqlite = require '../src/sqlite'
{ withWorld, runWay } = require './support/world'

USAGE_START = 'way — waystation CLI\n'

scenarios 'Use way from the terminal',
  'Show the usage with --help': ->
    help = runWay ['--help']
    assert.equal help.code, 0
    assert.ok help.stdout.startsWith USAGE_START
    for command in ['init', 'list', 'show', 'export', 'add', 'rename', 'sync']
      assert.match help.stdout, new RegExp "^  #{command}\\b", 'm'
    for option in ['--db   <path>', '-v, --verbose', '-V, --version', '-h, --help']
      assert.ok help.stdout.includes(option), option
    assert.deepEqual runWay(['-h']), help
    # After a command it still only shows the usage; the command does not run.
    assert.deepEqual runWay(['list', '--help']), help

  'No command shows the usage and fails': ->
    bare = runWay []
    assert.equal bare.code, 1
    assert.equal bare.stdout, runWay(['--help']).stdout

  'Print the version': ->
    # No HOME, so no database could be found even if one were looked for.
    version = runWay ['--version']
    assert.deepEqual version, { code: 0, stdout: '0.0.1\n', stderr: '' }
    assert.deepEqual runWay(['-V']), version

  'Use another database with --db': ->
    withWorld (world) ->
      env = { HOME: world.home }
      other = path.join world.home, 'alt', 'way.db'
      fs.mkdirSync path.dirname other
      runWay ['init'], { env }
      runWay ['init', '--db', other], { env }
      sqlite.openDatabase(world.dbPath).run "INSERT INTO flows (id, name) VALUES ('h1', 'Home flow')"
      sqlite.openDatabase(other).run "INSERT INTO flows (id, name) VALUES ('a1', 'Alt flow')"
      listed = runWay ['list', '--plain', '--db', other], { env }
      assert.equal listed.code, 0
      assert.match listed.stdout, /^a1\tAlt flow\t0\t/
      assert.ok not listed.stdout.includes 'Home flow'
      # The option may stand before the command too.
      assert.deepEqual runWay(['--db', other, 'list', '--plain'], { env }), listed

  'An error is one line': ->
    withWorld (world) ->
      env = { HOME: world.home }
      runWay ['init'], { env }
      result = runWay ['show', 'zzz'], { env }
      assert.deepEqual result, { code: 1, stdout: '', stderr: 'Error: No flow found matching "zzz"\n' }

  'Show the stack with -v': ->
    withWorld (world) ->
      env = { HOME: world.home }
      runWay ['init'], { env }
      result = runWay ['show', 'zzz', '-v'], { env }
      assert.equal result.code, 1
      lines = result.stderr.trimEnd().split '\n'
      assert.equal lines[0], 'Error: No flow found matching "zzz"'
      assert.ok lines.length > 2
      assert.match lines[2], /^\s+at /

  'An unknown command': ->
    result = runWay ['frob']
    assert.equal result.code, 1
    assert.equal result.stderr, 'Unknown command: frob\n\n'
    assert.ok result.stdout.startsWith USAGE_START

  'An unknown option': ->
    withWorld (world) ->
      result = runWay ['list', '--jsno'], { env: { HOME: world.home } }
      assert.equal result.code, 1
      assert.equal result.stdout, ''
      lines = result.stderr.trimEnd().split '\n'
      assert.equal lines.length, 1
      assert.match lines[0], /^Error: .*--jsno/

  'An option without its value': ->
    withWorld (world) ->
      world.write 'src/a.ts', 'const a = 1;\n'
      result = runWay ['add', 'src/a.ts:1', '--title'], { cwd: world.home, env: { HOME: world.home } }
      assert.equal result.code, 1
      assert.equal result.stdout, ''
      lines = result.stderr.trimEnd().split '\n'
      assert.equal lines.length, 1
      assert.match lines[0], /^Error: .*--title.*argument missing/
