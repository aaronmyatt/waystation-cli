# ──────────────────────────────────────────────────────────────────────────
# The golden check: does this build of `way` behave as the recorded one did?
#
#   npm run golden                     check bin/way
#   WAY_CMD="…" npm run golden         check another build of `way`
#   GOLDEN_RECORD=1 npm run golden     record again, after a change made on
#                                      purpose; then read the diff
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

compareStep = (step, actual, recorded) ->
  assert.ok recorded, "no recording for step \"#{step.name}\"; record it with GOLDEN_RECORD=1"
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
else
  describe 'The recorded session', ->
    sandbox = golden.makeSandbox()
    after -> golden.removeSandbox sandbox
    recordedRows = JSON.parse fs.readFileSync FILES.rows, 'utf8'
    recordedWrite = golden.parseTranscript fs.readFileSync FILES.write, 'utf8'
    recordedRead = golden.parseTranscript fs.readFileSync FILES.read, 'utf8'
    write = golden.runWrite sandbox, WRITE

    # One story told in order: init, then adds, then renames. Ids and times
    # differ on every run, so both sides were normalised.
    describe 'write half', ->
      for step, index in WRITE
        do (step, index) ->
          it step.name, -> compareStep step, write.results[index], recordedWrite[step.name]
      return

    # Against a database rebuilt from the recorded rows, so nothing varies
    # and the comparison is byte for byte.
    describe 'read half', ->
      results = golden.runRead sandbox, READ, recordedRows
      for step, index in READ
        do (step, index) ->
          it step.name, -> compareStep step, results[index], recordedRead[step.name]
      return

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
