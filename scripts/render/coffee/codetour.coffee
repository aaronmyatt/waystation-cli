#!/usr/bin/env coffee
# ──────────────────────────────────────────────────────────────────────────
# codetour.coffee <flowId> — a waystation flow as a CodeTour `.tour` file.
#
# CodeTour is a VS Code extension that replays a guided walk inside the
# editor: each step opens a file at a line and shows a comment. Put the
# output in a repo's `.tours/` folder and anyone with the extension can
# replay the flow, with no Waystation install.
#
# What becomes what:
#   • a step on one line   → { file, line }
#   • a step on a range    → { file, line: <last line>, selection: first..last }
#   • a note-only step     → a "content step": title and description, no file
#   • the flow's commit    → the tour's `ref`, which pins the tour to the
#                            commit its line numbers were captured at
#
# The flow arrives ready to render, from `way export <flowId> --json`
# (see _flow.coffee). Nothing here reshapes data: this file is the template.
#
# Ported from the TypeScript renderer this replaced. What that one printed is
# kept in tests/golden/render/, and tests/render.test.coffee holds this file
# to it byte for byte.
#
# References:
#   • Tour schema:                 https://aka.ms/codetour-schema
#   • Tour files and step types:   https://github.com/microsoft/codetour#tour-files
#   • JSON.stringify (key order):  https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/JSON/stringify
# ──────────────────────────────────────────────────────────────────────────

{ readArgs, loadFlow, emit, run } = require './_flow'

USAGE = '''
  codetour.coffee — a waystation flow as a VS Code CodeTour .tour file

  USAGE
    codetour.coffee <flowId> [-o FILE] [--db PATH] [--no-ref]

    <flowId>         A flow's id, or any part of its name. `-` reads
                     `way export <flow> --json` from stdin instead.
    -o, --out FILE   Write here instead of stdout.
    --db PATH        Use a non-default waystation database.
    --no-ref         Do not pin the tour to the flow's commit. The tour then
                     follows whatever is checked out, and its lines may drift.

  EXAMPLES
    codetour.coffee "export flow" -o .tours/export.tour
    codetour.coffee 3f2a9c1e --no-ref > flow.tour
'''

# One step of the tour. Keys are added in the order CodeTour's own files use,
# and JSON.stringify keeps that order.
tourStep = (s) ->
  # CodeTour shows the description as Markdown. An empty one is drawn as a
  # blank comment box, so the title stands in for it.
  step = { title: s.title, description: s.body or s.title }
  return step if not s.file or s.line is null
  step.file = s.file
  if s.endLine is null
    step.line = s.line
    return step
  # A range: select all of it and hang the comment under its last line.
  # Positions count from 1; `end.character` sits just past the last
  # character of the last line.
  lastLine = s.lines[s.lines.length - 1] ? ''
  step.line = s.endLine
  step.selection =
    start: { line: s.line, character: 1 }
    end: { line: s.endLine, character: lastLine.length + 1 }
  step

# Build the tour as an object. Kept apart from writing it as text, so a test
# can read its fields.
# `flow` is the view `way export --json` prints. opts: { pinRef: true }
buildCodeTour = (flow, opts = {}) ->
  # A key is only set when it has a value, so the ones with none are left
  # out, and the rest come out in reading order.
  tour = { $schema: 'https://aka.ms/codetour-schema', title: flow.name }
  tour.description = flow.description if flow.description
  tour.ref = flow.commit if (opts.pinRef ? true) and flow.commit
  tour.steps = (tourStep s for s in flow.steps)
  tour

# Render a flow as `.tour` JSON text.
renderCodeTour = (flow, opts = {}) -> JSON.stringify(buildCodeTour(flow, opts), null, 2) + '\n'

main = ->
  { flowId, values } = readArgs USAGE,
    'no-ref': { type: 'boolean' }
  emit renderCodeTour(loadFlow(flowId, values), { pinRef: not values['no-ref'] }), values.out

module.exports = { renderCodeTour, buildCodeTour }

# Only when run as a script, not when another file requires this one.
# https://nodejs.org/api/modules.html#accessing-the-main-module
run main if require.main is module

# ── REPL examples ────────────────────────────────────────────────────────
# Start a REPL in this folder with `coffee`, then paste:
#
# { buildCodeTour, renderCodeTour } = require './codetour'
#
# # 1. A tour of a flow in your database
# { loadFlow } = require './_flow'
# buildCodeTour(loadFlow 'export').steps.length
#
# # 2. A note-only step is a content step: no `file`
# note = { title: 'Intro', body: 'Hello', file: null, line: null, endLine: null, lines: [] }
# buildCodeTour({ name: 'Demo', steps: [note] }).steps[0]
# # → { title: 'Intro', description: 'Hello' }
#
# # 3. A code step carries its file and line
# code = { title: 'a.ts:7', body: '', file: 'a.ts', line: 7, endLine: null, lines: ['x'] }
# buildCodeTour({ name: 'Demo', steps: [code] }).steps[0]
# # → { title: 'a.ts:7', description: 'a.ts:7', file: 'a.ts', line: 7 }
#
# From a shell, saved where the extension looks for tours:
#   scripts/render/coffee/codetour.coffee "export flow" -o .tours/export.tour
#   way export "export flow" --json | scripts/render/coffee/codetour.coffee - > .tours/export.tour
