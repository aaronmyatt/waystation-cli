# ──────────────────────────────────────────────────────────────────────────
# The helpers: code two or more stories in src/big.coffee call.
#
# Code only one story calls lives in that story's section of the big file,
# not here. That keeps the big file reading as the stories alone. This file
# holds no story headings; the sync check fails if one appears.
#
# If this file grows past half the size of the big file, a group of helpers
# that belong together moves to a file of its own, and the big file's
# header says why (tests/big_file.test.coffee prints the share).
#
# What is here:
#   1. Stages          run a story's steps in order
#   2. JSON pointers   read and write a flow by path
#   3. The database    where it is, and opening it
#
# References:
#   • JSON Pointer (RFC 6901):  https://datatracker.ietf.org/doc/html/rfc6901
#   • path.join:                https://nodejs.org/api/path.html#pathjoinpaths
# ──────────────────────────────────────────────────────────────────────────

path = require 'node:path'

# ── 1. Stages ────────────────────────────────────────────────────────────

# Run `stages` in order. Each takes the context and `deps` and returns the
# context for the next one.
#
# The list is built where it is called, so a story can name stages that are
# defined further down the file. Two mistakes are easy in CoffeeScript and
# silent without these checks:
#   • a stage name that is misspelt or not defined yet is `undefined`;
#   • a function returns its last line, so a stage that ends in a loop or a
#     write returns that instead of the context.
runStages = (ctx, deps, stages) ->
  for stage, index in stages
    unless typeof stage is 'function'
      throw new TypeError "runStages: stage #{index + 1} of #{stages.length} is not a function"
    ctx = stage ctx, deps
    unless ctx? and typeof ctx is 'object'
      throw new TypeError "runStages: stage `#{stage.name or index + 1}` did not return its context"
  ctx

# ── 2. JSON pointers ─────────────────────────────────────────────────────
# A flow in memory is `{ flow: {…}, matches: [ {…}, … ] }` (the "aggregate").
# Stories read and write it through the paths in `P`, so a renamed field is
# a one-line change here. The syntax is RFC 6901:
#   "/flow/name"    a nested property
#   "/matches/0"    an array index
#   "/matches/-"    one past the end: appends, with `jpSet`

# `~1` stands for `/` and `~0` for `~` inside one part of a pointer.
untilde = (part) ->
  return part unless /~/.test part
  part.replace /~[01]/g, (found) -> if found is '~1' then '/' else '~'

# "/flow/name" → ['', 'flow', 'name']. An array of parts is taken as it is.
compilePointer = (pointer) ->
  if typeof pointer is 'string'
    parts = pointer.split '/'
    return parts if parts[0] is ''
  else if Array.isArray pointer
    return (String part for part in pointer)
  throw new Error 'Invalid JSON pointer.'

# Read the value at `pointer`, or undefined when the path runs out.
jpGet = (object, pointer) ->
  throw new Error 'Invalid input object.' unless typeof object is 'object'
  parts = compilePointer pointer
  return object if parts.length is 1
  for part, index in parts[1..]
    object = object[untilde part]
    return object if index is parts.length - 2
    return undefined unless typeof object is 'object' and object isnt null
  return

# Write `value` at `pointer`, making objects and arrays on the way as needed.
# Returns what was there before. A pointer through `__proto__`, `prototype`
# or `constructor` is ignored, so stored data can never reach Object's own
# prototype.
jpSet = (object, pointer, value) ->
  throw new Error 'Invalid input object.' unless typeof object is 'object'
  parts = compilePointer pointer
  part = ''
  position = 1
  while position < parts.length
    return object if parts[position] in ['constructor', 'prototype', '__proto__']
    part = untilde parts[position++]
    hasNext = position < parts.length
    if typeof object[part] is 'undefined'
      part = object.length if Array.isArray(object) and part is '-'
      if hasNext
        next = parts[position]
        # A number or `-` next means the missing piece is an array.
        object[part] = if (next isnt '' and next < Infinity) or next is '-' then [] else {}
    break unless hasNext
    object = object[part]
  old = object[part]
  if value is undefined then delete object[part] else object[part] = value
  old

# The paths into a flow aggregate. A string is a path; a function builds the
# path for step `i`.
P =
  flowId: '/flow/id'
  flowName: '/flow/name'
  flowDescription: '/flow/description'
  flowUpdatedAt: '/flow/updated_at'
  matches: '/matches'
  appendMatch: '/matches/-'
  matchKind: (i) -> "/matches/#{i}/content_kind"
  matchFilePath: (i) -> "/matches/#{i}/match/file_path"
  matchLineNo: (i) -> "/matches/#{i}/match/line_no"
  stepTitle: (i) -> "/matches/#{i}/step_content/title"

# ── 3. The database ──────────────────────────────────────────────────────

# Where the database is when --db does not say: the same place the VS Code
# extension keeps it.
defaultDbPath = (env) ->
  home = env.HOME ? env.USERPROFILE
  throw new Error 'Cannot resolve default DB path: $HOME is unset. Pass --db <path>.' unless home
  path.join home, '.waystation', 'way.db'

# Open the database a command works on. A story calls this only once it has
# checked its own arguments, so a mistyped command never touches the file.
openDb = (deps) -> deps.open deps.dbPath ? defaultDbPath deps.env

module.exports = { runStages, jpGet, jpSet, P, defaultDbPath, openDb }

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# { runStages, jpGet, jpSet, P } = require './src/big_helpers'
#
# # 1. Stages run in order and pass the context along
# double = (ctx) -> { ctx..., n: ctx.n * 2 }
# addOne = (ctx) -> { ctx..., n: ctx.n + 1 }
# runStages({ n: 4 }, {}, [addOne, double]).n          # → 10
#
# # 2. Read and write a flow by path
# flow = { flow: { name: 'A' }, matches: [] }
# jpSet flow, P.flowName, 'Renamed'
# jpSet flow, P.appendMatch, { content_kind: 'note', step_content: { title: 'Intro' } }
# jpGet flow, P.stepTitle(0)                           # → 'Intro'
