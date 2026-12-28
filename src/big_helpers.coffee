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
#   4. A flow          finding one by id or name, and loading it whole
#   5. Markdown        a flow as Markdown
#   6. The terminal    drawing Markdown: glow, bat, built in, or as it is
#
# References:
#   • JSON Pointer (RFC 6901):  https://datatracker.ietf.org/doc/html/rfc6901
#   • path.join:                https://nodejs.org/api/path.html#pathjoinpaths
#   • SQLite json_object():     https://sqlite.org/json1.html#jobj
#   • GitHub permalinks:        https://docs.github.com/en/repositories/working-with-files/using-files/getting-permanent-links-to-files
#   • glow:                     https://github.com/charmbracelet/glow
#   • bat:                      https://github.com/sharkdp/bat
#   • marked-terminal:          https://github.com/mikaelbr/marked-terminal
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

# ── 4. A flow ────────────────────────────────────────────────────────────

# Turn what the user typed into a flow's id. A word that is the id of a flow
# picks that flow. Otherwise it is looked for inside the names, and the flow
# touched last wins. Archived flows are never found.
# Ref: https://sqlite.org/lang_expr.html#like
resolveFlowId = (db, search) ->
  byId = db.get 'SELECT id FROM flows WHERE id = ? AND archived = 0', [search]
  return byId.id if byId
  byName = db.get """
    SELECT id, name FROM flows
    WHERE name LIKE ? AND archived = 0
    ORDER BY updated_at DESC
    LIMIT 1
  """, ["%#{search}%"]
  return byName.id if byName
  throw new Error "No flow found matching \"#{search}\""

# Load a flow and its steps as one object, the "aggregate":
#   { flow: { …the flows row… }, matches: [ { …step…, match, step_content } ] }
# `way show --json` prints exactly this.
loadAggregate = (db, flowId) ->
  runStages({ db, flowId }, {}, [loadFlowRow, loadFlowMatchesOrdered, assembleAggregate]).aggregate

loadFlowRow = (ctx) ->
  flow = ctx.db.get 'SELECT * FROM flows WHERE id = ? AND archived = 0', [ctx.flowId]
  throw new Error "Flow not found: #{ctx.flowId}" unless flow
  { ctx..., flow }

# One row per step, in order. The code a step points at and the note on it
# are each packed into one JSON column, so a step is one row whatever it
# holds. The VS Code extension runs the same query.
loadFlowMatchesOrdered = (ctx) ->
  rows = ctx.db.query """
    SELECT
      fm.id AS flow_match_id,
      fm.flows_id,
      fm.matches_id,
      fm.order_index,
      fm.content_kind,
      fm.content_id,
      fm.updated_at AS flow_match_updated_at,
      CASE WHEN m.id IS NOT NULL THEN
        json_object(
          'id', m.id,
          'line', m.line,
          'file_path', m.file_path,
          'repo_relative_file_path', m.repo_relative_file_path,
          'file_name', m.file_name,
          'line_no', m.line_no,
          'grep_meta', m.grep_meta,
          'git_repo_root', m.git_repo_root,
          'git_commit_sha', m.git_commit_sha,
          'git_branch', m.git_branch
        )
      END AS match,
      CASE WHEN sc.id IS NOT NULL THEN
        json_object(
          'id', sc.id,
          'title', sc.title,
          'body', sc.body,
          'file_path', sc.file_path
        )
      END AS step_content
    FROM flow_matches fm
    LEFT JOIN matches m ON m.id = fm.matches_id
    LEFT JOIN step_contents sc ON sc.id = fm.content_id
    WHERE fm.flows_id = ? AND fm.archived = 0
    ORDER BY fm.order_index ASC
  """, [ctx.flowId]
  { ctx..., rows }

# Build the aggregate. `name` leads the flow's keys, as it always has; the
# other keys follow in the order of the table's columns.
assembleAggregate = (ctx) ->
  aggregate = { flow: { name: '' }, matches: [] }
  jpSet aggregate, "/flow/#{key}", value for key, value of ctx.flow
  jpSet aggregate, P.appendMatch, stepFromRow row for row in ctx.rows
  { ctx..., aggregate }

# A key whose value is undefined is left out when the step is printed as
# JSON, so a note has no `match` and a bare capture has no `step_content`.
stepFromRow = (row) ->
  flow_match_id: row.flow_match_id
  flows_id: row.flows_id
  matches_id: row.matches_id ? undefined
  order_index: row.order_index
  content_kind: row.content_kind
  content_id: row.content_id
  updated_at: row.flow_match_updated_at
  match: if row.match then JSON.parse row.match else undefined
  step_content: if row.step_content then JSON.parse row.step_content else undefined

# ── 5. Markdown ──────────────────────────────────────────────────────────

# A link to the step's line on GitHub, on the branch it was captured from.
githubLink = (step) ->
  match = step.match
  return undefined unless match and match.git_repo_root and match.git_branch and match.file_path
  file = match.repo_relative_file_path or match.file_path
  "https://github.com/#{match.git_repo_root}/blob/#{match.git_branch}/#{file}#L#{match.line_no}"

# The code context stored with a match. It is JSON in a text column; text
# that is not JSON is kept as `{ raw }`.
parseGrepMeta = (raw) ->
  return undefined unless raw
  return raw unless typeof raw is 'string'
  try
    JSON.parse raw
  catch
    { raw }

# A step's heading line. `options` picks one of three link styles:
#   noInlineLinks   no link: for the terminal, where a long URL breaks badly
#   export          a GitHub link, when the step has one
#   neither         a link to the file itself
stepHeading = (step, number, options) ->
  heading = if step.step_content?.title then String step.step_content.title else "Step #{number}"
  return "\n## #{heading}" if options.noInlineLinks
  if options.export
    link = githubLink step
    return if link then "\n## [#{heading}](#{link})" else "\n## #{heading}"
  file = step.match?.file_path
  return "\n## #{heading}" unless file
  line = step.match.line_no
  linePart = if line and Number.isFinite Number line then "#L#{line}" else ''
  "\n## [#{heading}](/#{encodeURI file.split(/[\\\/]/).join('/') + linePart})"

# The code block for a step captured by `way add`: where it is, then each
# line with its number.
contextBlock = (step, meta, options) ->
  line = step.match?.line_no
  lines = meta.context_lines
  start = meta.context_start_line ? (if line then Math.max 1, line - Math.floor lines.length / 2 else 1)
  out = ''
  if options.export
    link = githubLink step
    out += "\n\n[View on GitHub](#{link})" if link
  else
    file = step.match?.repo_relative_file_path or step.match?.file_path
    out += "#{file} +#{meta.line or line or 1}" if file
  out += "\n```#{meta.language or 'text'}\n"
  for text, index in lines
    out += "   #{start + index}: #{String(text or '').replace /\r?\n$/, ''}\n"
  out + '```\n'

# The code block for a step stored by an older version: before, match and
# after as text, or just raw grep output.
legacyBlock = (meta) ->
  out = ''
  out += "> File: #{meta.file}\n" if meta.file
  out += "> Line: #{meta.line}\n" if meta.line
  if meta.raw and not meta.match and not meta.before and not meta.after
    return out + "\n```text\n#{String(meta.raw).trim()}\n```\n"
  out += "\n```#{meta.language or 'text'}\n"
  out += "#{String(meta[part]).trim()}\n" for part in ['before', 'match', 'after'] when meta[part]
  out + '```\n'

# A flow as Markdown: its name, its description, then each step as a
# heading, its note, and its code.
generateFlowMarkdown = (aggregate, options = {}) ->
  markdown = "# #{jpGet(aggregate, P.flowName) ? 'Untitled flow'}\n"
  description = jpGet aggregate, P.flowDescription
  markdown += "\n> #{description}\n" if description
  steps = jpGet(aggregate, P.matches) ? []
  return markdown + '\n_No matches found for this flow._' unless steps.length
  for step, index in steps
    markdown += stepHeading step, index + 1, options
    markdown += "\n\n#{step.step_content.body}" if step.step_content?.body
    meta = parseGrepMeta step.match?.grep_meta
    if meta
      markdown += '\n\n'
      markdown += if Array.isArray meta.context_lines then contextBlock step, meta, options else legacyBlock meta
    markdown += '\n'
  markdown

# ── 6. The terminal ──────────────────────────────────────────────────────

# The programs that can draw Markdown, in order of preference, and how each
# is asked to read it from stdin.
#   • glow is given no width. Its -w is the width to draw at, not a limit:
#     a large value pads every line with spaces.
#   • bat is told not to wrap, so code keeps the width it was written at.
EXTERNAL_RENDERERS =
  glow: ['-']
  bat: ['-l', 'md', '--style=plain', '--paging=never', '--wrap=never']

# Draw Markdown with marked and marked-terminal. They are loaded here, not
# at the top of the file, so commands that draw nothing never pay for them.
# Lines are not reflowed: the terminal wraps, which keeps paths and code whole.
# Ref: https://marked.js.org/using_advanced#options
renderInProcess = (markdown, width) ->
  { Marked } = require 'marked'
  { markedTerminal } = require 'marked-terminal'
  new Marked(markedTerminal { width, reflowText: no }).parse markdown

# Show Markdown in the terminal with the best renderer there is: glow, then
# bat, then the built-in one, then the Markdown as it stands. Returns a
# story result. glow and bat write to the terminal themselves, so for them
# there is nothing left to print.
#
# A test swaps `deps.run` to decide which programs "work", and
# `deps.renderer` to make the built-in one fail.
showInTerminal = (markdown, deps) ->
  for name, args of EXTERNAL_RENDERERS
    return {} if deps.run(name, args, { input: markdown, inherit: yes }).ok
  try
    rendered = (deps.renderer ? renderInProcess) markdown, 100
    { stdout: if rendered.endsWith '\n' then rendered else "#{rendered}\n" }
  catch err
    stderr: "[render] in-process renderer failed (#{err?.message ? err}); falling back to raw output.\n"
    stdout: "#{markdown}\n"

module.exports = {
  runStages, jpGet, jpSet, P, defaultDbPath, openDb
  resolveFlowId, loadAggregate, loadFlowRow, loadFlowMatchesOrdered, assembleAggregate, stepFromRow
  githubLink, parseGrepMeta, stepHeading, contextBlock, legacyBlock, generateFlowMarkdown
  EXTERNAL_RENDERERS, renderInProcess, showInTerminal
}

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
