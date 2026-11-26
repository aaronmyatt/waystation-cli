# ──────────────────────────────────────────────────────────────────────────
# The golden check: does this build of `way` behave as the recorded one did?
#
#   npm run golden                             check bin/way
#   WAY_CMD="…" npm run golden                 check another build, every step
#   GOLDEN_RECORD=1 WAY_CMD="…" npm run golden record (scripts/record-goldens.sh)
#
# The harness and the reasons behind it are in tests/support/golden.coffee;
# the session itself is tests/golden/steps.coffee.
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
crypto = require 'node:crypto'
assert = require 'node:assert/strict'
{ spawnSync } = require 'node:child_process'
{ describe, it, after } = require 'node:test'
golden = require './support/golden'
{ WRITE, READ } = require './golden/steps'

RECORD = process.env.GOLDEN_RECORD is '1'
FILES =
  write: path.join golden.GOLDEN, 'write.txt'
  read: path.join golden.GOLDEN, 'read.txt'
  rows: path.join golden.GOLDEN, 'session.json'

# While stories are still moving into the big file, bin/way only knows some
# commands. A step is checked once its command is in this list. An explicit
# WAY_CMD names a complete build, so then every step is checked.
COMMANDS_IN = ['cli', 'sync', 'init', 'list', 'show', 'export', 'rename', 'add']
ALL = ['cli', 'sync', 'init', 'list', 'show', 'export', 'rename', 'add']
commandsIn = if process.env.WAY_CMD or RECORD then ALL else COMMANDS_IN

# `cli` stands for steps with no command: --version, --help, no arguments,
# and a command nobody knows.
commandOf = (step) ->
  word = step.args.find (arg) -> not arg.startsWith '-'
  if word in ALL then word else 'cli'

isIn = (step) -> commandOf(step) in commandsIn

compareStep = (step, actual, recorded) ->
  assert.ok recorded, "no recording for step \"#{step.name}\"; run scripts/record-goldens.sh"
  assert.equal actual.code, recorded.code, "exit status of: #{actual.echo}"
  assert.equal actual.stdout, recorded.stdout, "stdout of: #{actual.echo}"
  if step.loose
    assert.match actual.stderr, step.loose
    assert.match recorded.stderr, step.loose
  else
    assert.equal actual.stderr, recorded.stderr, "stderr of: #{actual.echo}"
  assert.equal actual.file, recorded.file, "file written by: #{actual.echo}" if step.file

if RECORD
  sandbox = golden.makeSandbox()
  try
    write = golden.runWrite sandbox, WRITE
    read = golden.runRead sandbox, READ, write.rows
    fs.writeFileSync FILES.write, golden.formatTranscript write.results
    fs.writeFileSync FILES.read, golden.formatTranscript read
    fs.writeFileSync FILES.rows, JSON.stringify(write.rows, null, 2) + '\n'
    console.log "Recorded #{write.results.length} write steps and #{read.length} read steps from: #{golden.wayCommand()}"
  finally
    golden.removeSandbox sandbox
else if not commandsIn.length
  describe 'The recorded session', ->
    it.todo 'no command is in bin/way yet'
else
  describe 'The recorded session', ->
    sandbox = golden.makeSandbox()
    after -> golden.removeSandbox sandbox
    recordedRows = JSON.parse fs.readFileSync FILES.rows, 'utf8'
    recordedWrite = golden.parseTranscript fs.readFileSync FILES.write, 'utf8'
    recordedRead = golden.parseTranscript fs.readFileSync FILES.read, 'utf8'

    # The write half is one story told in order: a step only means something
    # if every step before it ran. So it is checked up to the first step
    # whose command is not in yet.
    reachable = []
    for step in WRITE
      break unless isIn step
      reachable.push step
    wholeSession = reachable.length is WRITE.length
    write = golden.runWrite sandbox, WRITE if wholeSession
    writeResults = if wholeSession then write.results else golden.runSteps sandbox, reachable

    describe 'write half', ->
      for step, index in reachable
        do (step, index) ->
          it step.name, -> compareStep step, writeResults[index], recordedWrite[step.name]
      it.todo "#{WRITE.length - reachable.length} later steps wait for their commands" unless wholeSession
      return

    describe 'read half', ->
      steps = READ.filter isIn
      results = golden.runRead sandbox, steps, recordedRows
      for step, index in steps
        do (step, index) ->
          it step.name, -> compareStep step, results[index], recordedRead[step.name]
      it.todo "#{READ.length - steps.length} steps wait for their commands" if steps.length < READ.length
      return

    return unless wholeSession

    it 'leaves the same rows in the database', ->
      assert.deepEqual write.rows, recordedRows

    # What other programs cut out of `way`'s output, checked on the real
    # output, before anything is normalised.
    describe 'the contract with other programs', ->
      raw = {}
      raw[result.name] = result.raw for result in write.results

      it 'the saved line gives up its flow id to the skills\' grep', ->
        assert.match raw['add-first'].stdout, /^Saved match [0-9a-f]{32} → flow [0-9a-f-]{36} \(step [0-9a-f-]{36}\)\n$/
        grep = spawnSync 'grep', ['-oE', 'flow [0-9a-f-]{36}'], { input: raw['add-first'].stdout, encoding: 'utf8' }
        assert.match grep.stdout, /^flow [0-9a-f-]{36}\n$/

      it 'a match id is sha256 of line|file_path|commit, cut to 32 characters', ->
        assert.ok write.rawRows.matches.length >= 6
        for match in write.rawRows.matches
          content = "#{match.line}|#{match.file_path}|#{match.git_commit_sha or 'unknown'}"
          # https://nodejs.org/api/crypto.html#cryptocreatehashalgorithm-options
          assert.equal match.id, crypto.createHash('sha256').update(content).digest('hex')[...32]

      it 'list --plain is four tab-separated fields a line', ->
        lines = raw['list-after-plain'].stdout.trimEnd().split '\n'
        assert.ok lines.length >= 3
        assert.equal line.split('\t').length, 4, line for line in lines

      it 'show --json has a whole-number line_no and an absolute file_path', ->
        { flow, matches } = JSON.parse raw['show-after-json'].stdout
        assert.match flow.id, /^[0-9a-f-]{36}$/
        assert.ok matches.length >= 4
        for step in matches
          assert.ok Number.isInteger step.match.line_no
          assert.ok path.isAbsolute step.match.file_path
        return
      return
    return
