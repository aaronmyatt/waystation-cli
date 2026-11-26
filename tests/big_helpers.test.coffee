# ──────────────────────────────────────────────────────────────────────────
# Unit tests for src/big_helpers.coffee: the code stories share.
#
# These are not scenarios. A scenario's test lives in tests/big.test.coffee
# under its story's name; a helper is tested here by what it does.
#
# Ref: https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
{ runStages, jpGet, jpSet, P } = require '../src/big_helpers'

describe 'runStages', ->
  it 'runs stages in order, passing the context along', ->
    addOne = (ctx) -> { ctx..., n: ctx.n + 1 }
    timesTen = (ctx) -> { ctx..., n: ctx.n * 10 }
    lessThree = (ctx) -> { ctx..., n: ctx.n - 3 }
    assert.equal runStages({ n: 4 }, {}, [addOne, timesTen, lessThree]).n, 47

  it 'gives every stage the same deps', ->
    seen = []
    note = (ctx, deps) ->
      seen.push deps.label
      ctx
    runStages {}, { label: 'x' }, [note, note]
    assert.deepEqual seen, ['x', 'x']

  it 'returns its input when there are no stages', ->
    assert.deepEqual runStages({ a: 5 }, {}, []), { a: 5 }

  it 'lets one list of stages be a stage of another', ->
    addOne = (ctx) -> { ctx..., n: ctx.n + 1 }
    addTwo = (ctx, deps) -> runStages ctx, deps, [addOne, addOne]
    double = (ctx) -> { ctx..., n: ctx.n * 2 }
    assert.equal runStages({ n: 3 }, {}, [addTwo, double]).n, 10

  it 'says so when a stage is not a function', ->
    assert.throws (-> runStages {}, {}, [((ctx) -> ctx), undefined]), /stage 2 of 2 is not a function/

  it 'says so when a stage forgets to return the context', ->
    forgetful = (ctx) ->
      ctx.done = yes
      return
    assert.throws (-> runStages {}, {}, [forgetful]), /stage `forgetful` did not return its context/

describe 'JSON pointers', ->
  it 'reads a field, and gives undefined when the path runs out', ->
    flow = { flow: { name: 'A', id: 'f1' }, matches: [] }
    assert.equal jpGet(flow, P.flowName), 'A'
    assert.equal jpGet(flow, P.flowId), 'f1'
    assert.equal jpGet(flow, '/missing/path'), undefined

  it 'writes a field', ->
    flow = { flow: { name: 'A' }, matches: [] }
    jpSet flow, P.flowName, 'Renamed'
    jpSet flow, P.flowDescription, 'desc'
    assert.deepEqual flow.flow, { name: 'Renamed', description: 'desc' }

  it 'makes the objects and arrays a new path needs', ->
    made = {}
    jpSet made, '/flow/name', 'A'
    jpSet made, '/matches/0/title', 'First'
    assert.deepEqual made, { flow: { name: 'A' }, matches: [{ title: 'First' }] }

  it 'appends to an array with "-"', ->
    flow = { flow: { name: '' }, matches: [] }
    jpSet flow, P.appendMatch, { order_index: 0, content_kind: 'note' }
    jpSet flow, P.appendMatch, { order_index: 1, content_kind: 'match' }
    assert.equal flow.matches.length, 2
    assert.equal jpGet(flow, P.matchKind(0)), 'note'
    assert.equal jpGet(flow, P.matchKind(1)), 'match'

  it 'never writes through a prototype', ->
    target = {}
    jpSet target, '/__proto__/polluted', 'x'
    jpSet target, '/constructor/polluted', 'x'
    jpSet target, '/prototype/polluted', 'x'
    assert.equal {}.polluted, undefined

  it 'gives the object itself for the empty pointer', ->
    target = { a: 1 }
    assert.equal jpGet(target, ''), target

  it 'removes a field when the value is undefined, and returns the old one', ->
    target = { a: 1 }
    assert.equal jpSet(target, '/a', undefined), 1
    assert.deepEqual target, {}

  it 'reads a step through the whole flow', ->
    flow = { flow: { name: '' }, matches: [] }
    jpSet flow, P.flowName, 'Demo'
    jpSet flow, P.appendMatch,
      content_kind: 'note'
      match: { file_path: '/w/a.ts', line_no: 3 }
      step_content: { title: 'Intro', body: 'Hello' }
    assert.equal jpGet(flow, P.flowName), 'Demo'
    assert.equal jpGet(flow, P.stepTitle(0)), 'Intro'
    assert.equal jpGet(flow, P.matchFilePath(0)), '/w/a.ts'
    assert.equal jpGet(flow, P.matchLineNo(0)), 3

  it 'refuses a pointer that does not start with a slash', ->
    assert.throws (-> jpGet {}, 'flow/name'), /Invalid JSON pointer/
