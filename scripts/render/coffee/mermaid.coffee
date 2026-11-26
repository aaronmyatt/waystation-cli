#!/usr/bin/env coffee
# ──────────────────────────────────────────────────────────────────────────
# mermaid.coffee <flowId> — a waystation flow as a Mermaid flowchart: the
# route as a map.
#
# Each step is a node, numbered in visit order. Steps are boxed by file, so
# a file visited twice shows both stops in one box with the route threading
# in and out. Note-only steps sit outside the boxes as rounded nodes.
#
# GitHub draws ```mermaid fences itself, so with --fenced the output drops
# straight into a README, an issue or a PR body.
#
# The flow arrives ready to render, from `way export <flowId> --json`
# (see _flow.coffee). Nothing here reshapes data: this file is the template.
#
# Ported from the TypeScript renderer this replaced. What that one printed is
# kept in tests/golden/render/, and tests/render.test.coffee holds this file
# to it byte for byte.
#
# References:
#   • Flowchart syntax (subgraphs, shapes, click):  https://mermaid.js.org/syntax/flowchart.html
#   • Entity codes for escaping label text:
#     https://mermaid.js.org/syntax/flowchart.html#entity-codes-to-escape-characters
#   • GitHub rendering:
#     https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/creating-diagrams
#   • Mermaid CLI (diagram → SVG):                  https://github.com/mermaid-js/mermaid-cli
# ──────────────────────────────────────────────────────────────────────────

{ fail, readArgs, loadFlow, emit, run } = require './_flow'

USAGE = '''
  mermaid.coffee — a waystation flow as a Mermaid flowchart

  USAGE
    mermaid.coffee <flowId> [-o FILE] [--db PATH] [--direction TD|LR] [--no-links] [--fenced]

    <flowId>         A flow's id, or any part of its name. `-` reads
                     `way export <flow> --json` from stdin instead.
    -o, --out FILE   Write here instead of stdout.
    --db PATH        Use a non-default waystation database.
    --direction DIR  TD reads top-down, LR left to right. Default TD.
    --no-links       Leave out the `click` lines that link nodes to GitHub.
    --fenced         Wrap the diagram in a ```mermaid fence, to paste into Markdown.

  EXAMPLES
    mermaid.coffee "export flow" -o export.mmd
    mermaid.coffee 3f2a9c1e --fenced >> README.md
'''

# Escape text for a quoted Mermaid label. Mermaid has no backslash escapes;
# it uses `#name;` and `#NN;` entity codes. `#` goes first, so the codes
# written by the later replacements are not escaped a second time.
escapeLabel = (text) ->
  text
    .replace(/#/g, '#35;')
    .replace(/&/g, '#amp;')
    .replace(/"/g, '#quot;')
    .replace(/</g, '#lt;')
    .replace(/>/g, '#gt;')

# One step as a node: a box with its line or range, or a rounded node for a
# step with no code behind it.
nodeLine = (step) ->
  title = "#{step.n} · #{escapeLabel step.title}"
  return """s#{step.n}(["#{title}"])""" unless step.file
  lines = if step.endLine then "L#{step.line}-#{step.endLine}" else "L#{step.line}"
  """s#{step.n}["#{title}<br/>#{lines}"]"""

# Render a flow as Mermaid flowchart source.
# `flow` is the view `way export --json` prints.
# opts: { direction: 'TD', links: true, fenced: false }
renderMermaid = (flow, opts = {}) ->
  out = [
    # `%%` starts a comment line, so the name must stay on one line.
    "%% Waystation flow: #{flow.name.replace /\s+/g, ' '}"
    "flowchart #{opts.direction ? 'TD'}"
  ]

  # One box per file, in the order the route first visits them.
  for file, i in flow.files
    out.push """  subgraph f#{i + 1}["#{escapeLabel file}"]"""
    out.push "    #{nodeLine s}" for s in flow.steps when s.file is file
    out.push '  end'
  out.push "  #{nodeLine s}" for s in flow.steps when not s.file

  # The route itself: each step to the one after it.
  out.push "  s#{i} --> s#{i + 1}" for i in [1...flow.steps.length] by 1

  # GitHub's own renderer ignores `click` (it runs Mermaid at its strict
  # security level); other viewers follow the links.
  if opts.links ? true
    out.push """  click s#{s.n} href "#{s.url}" _blank""" for s in flow.steps when s.url

  diagram = out.join('\n') + '\n'
  if opts.fenced then '```mermaid\n' + diagram + '```\n' else diagram

main = ->
  { flowId, values } = readArgs USAGE,
    direction: { type: 'string' }
    'no-links': { type: 'boolean' }
    fenced: { type: 'boolean' }
  direction = values.direction ? 'TD'
  fail "--direction must be TD or LR, not #{direction}" unless direction in ['TD', 'LR']
  diagram = renderMermaid loadFlow(flowId, values),
    { direction, links: not values['no-links'], fenced: values.fenced }
  emit diagram, values.out

module.exports = { renderMermaid, escapeLabel }

# Only when run as a script, not when another file requires this one.
# https://nodejs.org/api/modules.html#accessing-the-main-module
run main if require.main is module

# ── REPL examples ────────────────────────────────────────────────────────
# Start a REPL in this folder with `coffee`, then paste:
#
# { escapeLabel, renderMermaid } = require './mermaid'
#
# # 1. The map of a flow in your database
# { loadFlow } = require './_flow'
# console.log renderMermaid loadFlow 'export'
#
# # 2. Two steps in one file: one box, one arrow
# step = (n, line) -> { n, title: "Stop #{n}", file: 'a.ts', line, endLine: null, url: null }
# console.log renderMermaid { name: 'Demo', files: ['a.ts'], steps: [step(1, 3), step(2, 9)] }
# # %% Waystation flow: Demo
# # flowchart TD
# #   subgraph f1["a.ts"]
# #     s1["1 · Stop 1<br/>L3"]
# #     s2["2 · Stop 2<br/>L9"]
# #   end
# #   s1 --> s2
#
# # 3. Quotes and angle brackets cannot break out of a label
# escapeLabel 'say "hi" <b>'   # → 'say #quot;hi#quot; #lt;b#gt;'
#
# From a shell:
#   scripts/render/coffee/mermaid.coffee "export flow" -o export.mmd
#   way export "export flow" --json | scripts/render/coffee/mermaid.coffee - --fenced
#   mmdc -i export.mmd -o export.svg -b transparent     # Mermaid CLI: the map as an SVG
