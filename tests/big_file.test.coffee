# ──────────────────────────────────────────────────────────────────────────
# The sync check: do the stories and the big file agree?
#
# A plain test. It reads the feature files with the real Gherkin parser and
# the big file's heading comments line by line. It needs no agent, and the
# same files always give the same answer.
#
#   npm run check          once
#   npm run check:watch    again on every save of a feature file or the big file
#
# The checker itself is `checkSync` in tests/support/features.coffee. The
# second half of this file feeds it small made-up stories to prove it catches
# each kind of mismatch.
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
support = require './support/features'

read = (file) -> if fs.existsSync file then fs.readFileSync file, 'utf8' else ''

describe 'The stories and the big file agree', ->
  stories = support.loadFeatures()
  bigText = read support.BIG_FILE

  it 'every heading names something real, in story order', ->
    adjacent = for file in support.ADJACENT_FILES when fs.existsSync file
      { file: path.relative(support.ROOT, file), text: read file }
    result = support.checkSync
      features: stories
      bigText: bigText
      adjacent: adjacent
      movingIn: support.STORIES_STILL_MOVING_IN
    console.log "#{result.storiesIn} of #{result.storiesTotal} stories are in the big file"
    assert.deepEqual result.errors, []

  # The tripwire: when shared code outgrows the stories, a group of helpers
  # that belong together moves to a file of its own, and the big file's
  # header says why.
  it 'the helpers file stays under half the size of the big file', ->
    big = support.codeLines bigText
    helpers = support.codeLines read support.HELPERS_FILE
    return unless big and helpers
    share = helpers / big
    console.log "helpers are #{Math.round share * 100}% of the big file (#{helpers} of #{big} code lines)"
    # While stories are moving in the big file is still small, so only report.
    return if support.STORIES_STILL_MOVING_IN
    assert.ok share <= 0.5, "src/big_helpers.coffee is #{Math.round share * 100}% of src/big.coffee"

# ── The checker catches each kind of mismatch ────────────────────────────

SHOP = [
  {
    name: 'Apply a discount code'
    file: 'capabilities/apply-a-discount-code/apply-a-discount-code.feature'
    rules: [{ name: 'Codes run out' }]
    scenarios: [
      { name: 'Apply a valid code', rule: null }
      { name: 'Reject an expired code', rule: 'Codes run out' }
    ]
  }
  {
    name: 'Check out'
    file: 'capabilities/check-out/check-out.feature'
    rules: []
    scenarios: [{ name: 'Pay by card', rule: null }]
  }
]

AGREEING = '''
  # Feature: Apply a discount code
  # Scenario: Apply a valid code
  applyCode = (cart, code) -> cart
  # Rule: Codes run out
  isExpired = (code) -> no

  # Feature: Check out
  placeOrder = (cart) -> cart
'''

errorsFor = (bigText, options = {}) ->
  support.checkSync({ features: SHOP, bigText, options... }).errors

describe 'The sync check', ->
  it 'passes when every heading names something real', ->
    assert.deepEqual errorsFor(AGREEING), []

  it 'lets a scenario go without a comment', ->
    assert.ok not /Reject an expired code/.test AGREEING
    assert.deepEqual errorsFor(AGREEING), []

  it 'counts stories that are still moving in', ->
    onlyOne = AGREEING.split('# Feature: Check out')[0]
    result = support.checkSync { features: SHOP, bigText: onlyOne, movingIn: yes }
    assert.deepEqual result.errors, []
    assert.equal "#{result.storiesIn} of #{result.storiesTotal}", '1 of 2'

  it 'fails on a story with no section, once every story is in', ->
    onlyOne = AGREEING.split('# Feature: Check out')[0]
    [error] = errorsFor onlyOne
    assert.match error, /^check-out\.feature: "Feature: Check out" has no section/

  it 'fails on a story heading in the helpers file', ->
    adjacent = [{ file: 'src/big_helpers.coffee', text: 'x = 1\n# Feature: Apply a discount code' }]
    [error] = errorsFor AGREEING, { adjacent }
    assert.match error, /^src\/big_helpers\.coffee:2: .* belongs in src\/big\.coffee/

  it 'fails on a wrapped comment that reads as a heading', ->
    wrapped = AGREEING.replace 'isExpired =', '# Scenario: or Feature: line\nisExpired ='
    [error] = errorsFor wrapped
    assert.match error, /^src\/big\.coffee:5: "Scenario: or Feature: line" isn't in/

  it 'fails on a Scenario comment that names no scenario', ->
    [error] = errorsFor AGREEING.replace 'Apply a valid code', 'Apply a vaild code'
    assert.match error, /^src\/big\.coffee:2: "Scenario: Apply a vaild code" isn't in apply-a-discount-code\.feature/

  it 'fails on a Feature comment that names no Feature', ->
    errors = errorsFor AGREEING.replace 'Apply a discount code', 'Apply a discont code'
    assert.match errors[0], /^src\/big\.coffee:1: no capability has "Feature: Apply a discont code"/

  it 'fails on a Rule the Feature does not have, and lists the ones it has', ->
    [error] = errorsFor AGREEING.replace 'Codes run out', 'Codes never run out'
    assert.match error, /^src\/big\.coffee:1: .* must have these Rules, in this order: Codes run out/

  it 'fails on sections out of order', ->
    [first, second] = AGREEING.split '\n\n'
    [error] = errorsFor "#{second}\n\n#{first}"
    assert.match error, /"Feature: Apply a discount code" is out of order; sections follow the capabilities folders/

  it 'fails when a scenario is renamed under its comment', ->
    renamed = structuredClone SHOP
    renamed[0].scenarios[0].name = 'Apply a code'
    { errors } = support.checkSync { features: renamed, bigText: AGREEING }
    assert.match errors[0], /^src\/big\.coffee:2: "Scenario: Apply a valid code" isn't in/

  it 'gives the same answer twice', ->
    assert.deepEqual errorsFor(AGREEING), errorsFor(AGREEING)
