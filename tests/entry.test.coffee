# ──────────────────────────────────────────────────────────────────────────
# The finder (scripts/entry.coffee), driven with a small made-up shop so the
# expected line numbers are easy to read off the text below.
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
entry = require '../scripts/entry'

# Line numbers:        1 … 14
BIG = '''
  # Feature: Apply a discount code
  # Rule: Codes run out
  # Scenario: Apply a valid code
  applyCode = (cart, code) ->
    return cart if isExpired code
    cart.total -= code.off
    cart

  isExpired = (code) ->
    code.until < Date.now()

  # Feature: Browse the shop from the keyboard
  # Done wholly at the edge: see the key bindings in the terminal UI.

  module.exports = { applyCode, isExpired }
'''

STORIES = [
  {
    name: 'Apply a discount code'
    rules: [{ name: 'Codes run out' }]
    scenarios: [
      { name: 'Apply a valid code', tags: [], rule: 'Codes run out' }
      { name: 'Reject an expired code', tags: [], rule: 'Codes run out' }
    ]
  }
  {
    name: 'Browse the shop from the keyboard'
    rules: []
    scenarios: [{ name: 'Move with the arrow keys', tags: [], rule: null }]
  }
  {
    name: 'Check out'
    rules: []
    scenarios: [{ name: 'Pay by card', tags: [], rule: null }]
  }
]

look = (query, debug = no) -> entry.lookup { query, debug, bigText: BIG, stories: STORIES }

describe 'The finder', ->
  it 'jumps to a scenario\'s code', ->
    { code, out } = look 'Apply a valid code'
    assert.equal code, 0
    assert.deepEqual out, [
      'src/big.coffee:3-10  Scenario: Apply a valid code'
      '  applyCode  src/big.coffee:4'
      '  isExpired  src/big.coffee:9'
    ]

  it 'takes part of a name, in any case', ->
    assert.equal look('VALID').out[0], 'src/big.coffee:3-10  Scenario: Apply a valid code'

  it 'prefers a heading named word for word over one that contains the name', ->
    # "Codes run out" is a Rule; nothing else is named exactly that.
    assert.equal look('codes run out').out[0], 'src/big.coffee:2-10  Rule: Codes run out'

  it 'lands a scenario with no comment on its Rule\'s section', ->
    { out } = look 'Reject an expired code'
    assert.equal out[0], 'src/big.coffee:2-10  Rule: Codes run out'
    assert.match out[1], /has no comment of its own/

  it 'prints a Feature\'s whole section', ->
    assert.equal look('Apply a discount code').out[0], 'src/big.coffee:1-10  Feature: Apply a discount code'

  it 'shows where a pointer section says its code is', ->
    { code, out } = look 'Browse the shop from the keyboard'
    assert.equal code, 0
    assert.equal out[0], 'src/big.coffee:12-13  Feature: Browse the shop from the keyboard'
    assert.match out.join('\n'), /Done wholly at the edge/

  it 'ends a Rule at the next Rule, even with no code between them', ->
    big = """
      # Feature: Show a flow
      # Rule: Drawn by the best renderer
      # The code is in the helpers.

      # Rule: For scripts
      rawSummary = (flow) -> flow
    """
    stories = [{ name: 'Show a flow', rules: [{ name: 'Drawn by the best renderer' }, { name: 'For scripts' }], scenarios: [] }]
    { out } = entry.lookup { query: 'Drawn by the best renderer', bigText: big, stories }
    assert.equal out[0], 'src/big.coffee:2-3  Rule: Drawn by the best renderer'
    assert.match out.join('\n'), /No functions here/

  it 'fails on a name nothing matches', ->
    { code, err } = look 'Refund a code'
    assert.equal code, 1
    assert.deepEqual err, ['Nothing in src/big.coffee is named "Refund a code". Is its story in yet?']

  it 'fails the same way on a story that is not in yet', ->
    assert.equal look('Pay by card').code, 1

  it 'asks which, when part of a name fits several headings', ->
    { code, err } = look 'code'
    assert.equal code, 1
    assert.match err[0], /^Several headings contain "code"/

  it 'works out a debugger command for a scenario', ->
    { code, out, plan } = look 'Apply a valid code', yes
    assert.equal code, 0
    assert.deepEqual (stop.name for stop in plan.stops), ['applyCode', 'isExpired']
    assert.ok plan.stops.every (stop) -> Number.isInteger(stop.jsLine) and stop.jsLine > stop.line
    assert.ok '--test-name-pattern=^Apply a discount code Apply a valid code$' in plan.launch
    assert.match out.join('\n'), /sb\('big\.coffee', \d+\)\s+# applyCode, src\/big\.coffee:4/

  it 'says --debug takes a scenario\'s name', ->
    { code, out, err } = look 'Apply a discount code', yes
    assert.equal code, 1
    assert.equal out[0], 'src/big.coffee:1-10  Feature: Apply a discount code'
    assert.match err[0], /--debug takes a scenario's name/

  it 'says a pointer section has nothing to debug', ->
    { code, err } = look 'Move with the arrow keys', yes
    assert.equal code, 1
    assert.match err[0], /has no functions to stop in/

  it 'escapes a name before using it as a pattern', ->
    stories = [{ name: 'List flows', rules: [], scenarios: [{ name: '--json wins (always)', tags: [], rule: null }] }]
    big = '# Feature: List flows\nlistFlows = (opts) ->\n  opts\n'
    { plan } = entry.lookup { query: '--json wins', debug: yes, bigText: big, stories }
    assert.ok '--test-name-pattern=^List flows --json wins \\(always\\)$' in plan.launch
