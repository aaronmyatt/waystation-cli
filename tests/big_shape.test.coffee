# ──────────────────────────────────────────────────────────────────────────
# The shape check: rules that keep a big CoffeeScript file safe to grow.
#
#   1. Functions stay short, so a section splits into named functions the
#      finder can list.
#   2. No function assigns to a name defined at the top level. CoffeeScript
#      has no `var` or `let`: inside a function, `pad = 2` overwrites a
#      top-level `pad` if one exists, silently. In one big scope that is easy
#      to do by accident.
#   3. Every top-level function is written `name = (args) ->` on one line, so
#      the finder's line-by-line reading sees the same functions the
#      compiler does.
#   4. Every function in the big file is on its export, so tests reach every
#      section through that one export.
#
# These need a compile, so they are kept out of the on-save sync check.
#
# References:
#   • CoffeeScript AST:      https://coffeescript.org/#ast
#   • Lexical scoping:       https://coffeescript.org/#lexical-scope
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
CoffeeScript = require 'coffeescript'
support = require './support/features'

# The longest a top-level function may be, in lines, comments included.
MAX_FUNCTION_LINES = 60

SOURCES = (file for file in [support.BIG_FILE, support.ADJACENT_FILES...] when fs.existsSync file)

FUNCTION_TYPES = ['FunctionExpression', 'ArrowFunctionExpression']
SKIPPED_KEYS = ['loc', 'range', 'start', 'end', 'extra', 'tokens', 'comments']

# Every identifier a pattern binds: `a`, `{ a, b }`, `[a, b]`, `{ a: { b } }`.
boundNames = (node) ->
  return [] unless node
  switch node.type
    when 'Identifier' then [node.name]
    when 'ObjectPattern' then node.properties.flatMap (property) -> boundNames property.value ? property.argument
    when 'ArrayPattern' then node.elements.flatMap boundNames
    when 'AssignmentPattern' then boundNames node.left
    when 'RestElement' then boundNames node.argument
    else []

# Visit every node below `node`, telling `visit` how many functions deep it is.
walk = (node, depth, visit) ->
  return unless node and typeof node is 'object'
  if Array.isArray node
    walk child, depth, visit for child in node
    return
  visit node, depth if node.type
  inner = if node.type in FUNCTION_TYPES then depth + 1 else depth
  for key, value of node when key not in SKIPPED_KEYS
    walk value, inner, visit
  return

# What the compiler sees in one file.
#   topLevel    every name assigned at the top level
#   functions   [{ name, line, endLine }] for top-level `name = ->`
#   clobbers    [{ name, line }] assignments to a top-level name inside a function
inspect = (text) ->
  program = CoffeeScript.compile(text, { ast: yes }).program
  topLevel = []
  functions = []
  for statement in program.body
    assignment = statement.expression
    continue unless statement.type is 'ExpressionStatement' and assignment?.type is 'AssignmentExpression'
    topLevel.push boundNames(assignment.left)...
    continue unless assignment.left.type is 'Identifier' and assignment.right.type in FUNCTION_TYPES
    functions.push
      name: assignment.left.name
      line: statement.loc.start.line
      endLine: statement.loc.end.line
  clobbers = []
  walk program.body, 0, (node, depth) ->
    return unless depth > 0
    targets = switch node.type
      when 'AssignmentExpression' then boundNames node.left
      when 'For' then [boundNames(node.name)..., boundNames(node.index)...]
      else []
    for name in targets when name in topLevel
      clobbers.push { name, line: node.loc.start.line }
  { topLevel, functions, clobbers }

describe 'The big file keeps its shape', ->
  for file in SOURCES
    do (file) ->
      name = path.relative support.ROOT, file
      text = fs.readFileSync file, 'utf8'
      seen = inspect text

      it "#{name}: functions are #{MAX_FUNCTION_LINES} lines or fewer", ->
        long = for fn in seen.functions when fn.endLine - fn.line + 1 > MAX_FUNCTION_LINES
          "#{name}:#{fn.line}: #{fn.name} is #{fn.endLine - fn.line + 1} lines"
        assert.deepEqual long, []

      it "#{name}: no function assigns to a top-level name", ->
        found = ("#{name}:#{clobber.line}: assigns to top-level `#{clobber.name}`" for clobber in seen.clobbers)
        assert.deepEqual found, []

      it "#{name}: the finder sees every function the compiler sees", ->
        byLine = ("#{fn.name}:#{fn.line}" for fn in support.readFunctions text)
        compiled = ("#{fn.name}:#{fn.line}" for fn in seen.functions)
        assert.deepEqual byLine, compiled

  it 'src/big.coffee: every function is on the export', ->
    exported = Object.keys require support.BIG_FILE
    functions = (fn.name for fn in inspect(fs.readFileSync support.BIG_FILE, 'utf8').functions)
    missing = (fn for fn in functions when fn not in exported)
    assert.deepEqual missing, []
  return

# The checker catches what it is there to catch.
describe 'The shape check', ->
  it 'sees a function overwrite a top-level name', ->
    { clobbers } = inspect '''
      pad = (text) -> text
      render = (rows) ->
        pad = 2
        rows
    '''
    assert.deepEqual clobbers, [{ name: 'pad', line: 3 }]

  it 'sees a loop variable and a destructured name do the same', ->
    { clobbers } = inspect '''
      { join } = require 'node:path'
      row = (cells) -> cells
      render = (rows) ->
        for row in rows
          [join] = row
        rows
    '''
    assert.deepEqual (clobber.name for clobber in clobbers).sort(), ['join', 'row']

  it 'lets a parameter share a top-level name', ->
    { clobbers } = inspect '''
      row = (cells) -> cells
      render = (row) -> row
    '''
    assert.deepEqual clobbers, []
