#!/usr/bin/env coffee
# ──────────────────────────────────────────────────────────────────────────
# render.coffee <format> [flowId] — one flow in one format, or in all of them.
#
#   render.coffee <format> [flowId]              one format → stdout
#   render.coffee all [flowId] [--out-dir DIR]   every format → files in DIR,
#                                                then built with typst, mmdc,
#                                                marp and Chrome where present
#
#   format: html | mermaid | marp | codetour | typst
#
# A wrapper. The rendering is done by the scripts beside this one, which it
# loads as modules: html.coffee, mermaid.coffee, marp.coffee, codetour.coffee.
# Like them it reads the view `way export <flowId> --json` prints (see
# _flow.coffee) and reshapes nothing.
#
# It reads its own command line, because it takes two words (a format, then
# a flow) where `readArgs` in _flow.coffee takes one.
#
# Ported from the TypeScript wrapper this replaced. Two things changed with
# the move to the exported view:
#   • The second word names a flow, as it does for the other scripts. It used
#     to be a file path. A file is piped in: `render.coffee html - < view.json`.
#   • The input is the view, not the stored rows of `way show --json` or the
#     Markdown of `way export --frontmatter`.
#
# References:
#   • util.parseArgs:           https://nodejs.org/api/util.html#utilparseargsconfig
#   • child_process.spawnSync:  https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
#   • process.exitCode:         https://nodejs.org/api/process.html#processexitcode_1
#   • url.pathToFileURL:        https://nodejs.org/api/url.html#urlpathtofileurlpath-options
#   • Typst CLI:                run `typst compile --help`
#   • Mermaid CLI:              https://github.com/mermaid-js/mermaid-cli
#   • Marp CLI:                 https://github.com/marp-team/marp-cli
#   • Headless Chrome:          https://developer.chrome.com/docs/chromium/headless
# ──────────────────────────────────────────────────────────────────────────

{ spawnSync } = require 'node:child_process'
fs = require 'node:fs'
os = require 'node:os'
path = require 'node:path'
url = require 'node:url'
{ parseArgs } = require 'node:util'
{ slugify, fail, loadFlow, emit, run } = require './_flow'
{ renderCodeTour } = require './codetour'
{ renderHtml } = require './html'
{ renderMarp } = require './marp'
{ renderMermaid } = require './mermaid'

USAGE = '''
  render.coffee — a waystation flow in one format, or in every format

  USAGE
    render.coffee <format> [flowId] [-o FILE] [--db PATH]    Print one format.
    render.coffee all [flowId] [--out-dir DIR] [--db PATH]   Write every format.

  FORMATS
    html       Self-contained page (inline CSS, no JS).
    mermaid    Flowchart of the route, boxed by file.
    marp       Slide deck markdown, one step per slide.
    codetour   VS Code CodeTour .tour JSON.
    typst      The flow as JSON for the Typst templates (flow, cards, map).

  OPTIONS
    [flowId]         A flow's id, or any part of its name. Left out, or `-`,
                     reads `way export <flow> --json` from stdin instead.
    -o, --out FILE   One format: write here instead of stdout.
    --out-dir DIR    all: the folder to fill. Default dist/render.
    --db PATH        Use a non-default waystation database.

  EXAMPLES
    render.coffee mermaid "export flow" > export.mmd
    way export "export flow" --json | render.coffee marp > deck.md
    render.coffee all "export flow" --out-dir out
'''

# The static Typst templates, copied beside the data file by `all`.
TEMPLATES = ['lib.typ', 'flow.typ', 'cards.typ', 'map.typ']
TEMPLATE_DIR = path.join __dirname, '..', 'templates'

# The flow as the data file the Typst templates load with `json()`. Every
# step key is always there (null when unknown), which Typst reads as `none`.
# Ref: https://typst.app/docs/reference/data-loading/json/
renderTypstData = (flow) -> JSON.stringify(flow, null, 2) + '\n'

# The text renderers, by format name. Each is pure: the view in, text out.
RENDERERS =
  html: renderHtml
  mermaid: renderMermaid
  marp: renderMarp
  codetour: renderCodeTour
  typst: renderTypstData

# ── Outside tools ────────────────────────────────────────────────────────

# Run an outside tool in `cwd`. Returns false, and says why, when the tool is
# not installed or fails, so one missing tool never stops the rest.
tryRun = (cmd, args, cwd) ->
  # stdin is closed ('ignore'): none of these tools reads it, and Marp CLI
  # waits on an open, non-terminal stdin.
  # https://nodejs.org/api/child_process.html#optionsstdio
  res = spawnSync cmd, args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }
  if res.error
    missing = res.error.code is 'ENOENT'
    console.error "  skip  #{cmd}: #{if missing then 'not on PATH' else res.error.message}"
    return false
  unless res.status is 0
    console.error "  FAIL  #{cmd} #{args.join ' '}\n#{res.stderr}"
    return false
  # Tools like typst warn on stderr even when they succeed; pass that on.
  console.error res.stderr.trim() if res.stderr.trim()
  true

# Where to look for a browser, in order. $CHROME_PATH wins. The app-bundle
# paths are macOS; the bare names are Linux installs on PATH.
browserCandidates = ->
  candidates = [
    process.env.CHROME_PATH ? ''
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
    '/Applications/Chromium.app/Contents/MacOS/Chromium'
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge'
    '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser'
    'google-chrome'
    'chromium'
    'chromium-browser'
    'microsoft-edge'
  ]
  # A bare name is left for PATH to find; a full path must be a file that is there.
  candidates.filter (name) -> name and (not name.startsWith('/') or fs.existsSync name)

# Print an HTML file to PDF with headless Chrome. The page's own `@media
# print` and `@page` rules (html.coffee) decide the layout; this only drives
# the browser. Returns false when no browser could do it.
#
#   --headless=new                   no window
#   --user-data-dir=<temp>           a throwaway profile, so the run never
#                                    touches a Chrome that is already open
#   --no-pdf-header-footer           no date and URL in the margins
#   --generate-pdf-document-outline  PDF bookmarks from the headings
#
# Ref: https://developer.chrome.com/docs/chromium/headless
htmlToPdf = (htmlPath, pdfPath) ->
  profile = fs.mkdtempSync path.join(os.tmpdir(), 'way-render-')
  try
    for browser in browserCandidates()
      args = [
        '--headless=new'
        "--user-data-dir=#{profile}"
        '--no-pdf-header-footer'
        '--generate-pdf-document-outline'
        "--print-to-pdf=#{pdfPath}"
        url.pathToFileURL(htmlPath).href
      ]
      res = spawnSync browser, args, { encoding: 'utf8' }
      return true if not res.error and res.status is 0 and fs.existsSync pdfPath
    console.error '  skip  html → pdf: no Chromium-family browser found (set CHROME_PATH)'
    false
  finally
    fs.rmSync profile, { recursive: true, force: true }

# ── `all`: every format, in one folder ───────────────────────────────────

# Compile the Typst templates in `typstDir`, which already holds flow.json.
# The output format follows the file extension; `{0p}` in a name is the page
# number, zero-padded, so a template with many pages writes many files.
buildWithTypst = (slug, outDir, typstDir) ->
  # Copy the templates beside the data, so the folder compiles on its own
  # and a template can be changed there without touching the originals.
  for name in TEMPLATES
    fs.copyFileSync path.join(TEMPLATE_DIR, name), path.join(typstDir, name)
  typst = (args...) -> tryRun 'typst', ['compile', '--input', 'flow=flow.json', args...], typstDir
  cards = path.join typstDir, 'cards'

  # The document. It sits beside the PDF printed from the HTML, under its own name.
  if typst 'flow.typ', "../#{slug}.typst.pdf"
    console.log "  built #{path.join outDir, "#{slug}.typst.pdf"}"
  # One card per step, as PNG and as SVG.
  if typst '--ppi', '144', 'cards.typ', 'cards/card-{0p}.png'
    console.log "  built #{cards}/card-N.png"
  if typst 'cards.typ', 'cards/card-{0p}.svg'
    console.log "  built #{cards}/card-N.svg"

  # The route map: the whole flow as one picture. The full map is one column
  # read top to bottom; the titles-only overview wraps into rows.
  maps = [
    ["#{slug}.map.svg", []]
    ["#{slug}.map.png", ['--ppi', '144']]
    ["#{slug}.map-overview.svg", ['--input', 'detail=titles']]
  ]
  for [name, extra] in maps
    console.log "  built #{path.join outDir, name}" if typst extra..., 'map.typ', "../#{name}"
  return

# Write every format into `outDir` (an absolute path), then build what the
# installed tools can. Says what it wrote and built, one line each.
renderAll = (flow, outDir) ->
  slug = slugify flow.name
  typstDir = path.join outDir, 'typst'
  fs.mkdirSync path.join(typstDir, 'cards'), { recursive: true }
  write = (name, text) ->
    fs.writeFileSync path.join(outDir, name), text
    console.log "  wrote #{path.join outDir, name}"

  write "#{slug}.html", renderHtml flow
  # The PDF is the HTML page printed: one layout for screen and paper.
  pdf = path.join outDir, "#{slug}.pdf"
  console.log "  built #{pdf} (from the HTML)" if htmlToPdf path.join(outDir, "#{slug}.html"), pdf
  write "#{slug}.mmd", renderMermaid flow
  write "#{slug}.marp.md", renderMarp flow
  write "#{slug}.tour", renderCodeTour flow
  write path.join('typst', 'flow.json'), renderTypstData flow

  buildWithTypst slug, outDir, typstDir

  # Mermaid CLI: the route as an SVG.
  if tryRun 'mmdc', ['-i', "#{slug}.mmd", '-o', "#{slug}.mmd.svg", '-b', 'transparent'], outDir
    console.log "  built #{path.join outDir, "#{slug}.mmd.svg"}"
  # Marp CLI: the deck as one HTML file. HTML needs no browser; a PDF or a
  # PowerPoint would start one.
  if tryRun 'marp', ["#{slug}.marp.md", '-o', "#{slug}.slides.html"], outDir
    console.log "  built #{path.join outDir, "#{slug}.slides.html"}"
  return

# ── Entry point ──────────────────────────────────────────────────────────

main = ->
  try
    { values, positionals } = parseArgs
      args: process.argv[2..]
      options:
        out: { type: 'string', short: 'o' }
        'out-dir': { type: 'string' }
        db: { type: 'string' }
        help: { type: 'boolean', short: 'h' }
      allowPositionals: true
  catch err
    fail "#{err.message}\n\n#{USAGE}"
  [format, flowId = '-'] = positionals
  # As `way` does it: asked for, the usage is the answer; with no format to
  # render, it is printed all the same, and the run fails.
  if values.help or not format
    console.log USAGE
    process.exitCode = if values.help then 0 else 1
    return
  # A flow name of several words needs quotes; without them the first word
  # alone would pick the flow.
  fail "expected a <format> and at most one <flowId>\n\n#{USAGE}" if positionals.length > 2
  if format is 'all'
    fail '--out is for one format; `all` takes --out-dir' if values.out
    renderAll loadFlow(flowId, values), path.resolve(values['out-dir'] ? 'dist/render')
    return
  fail "unknown format \"#{format}\"\n\n#{USAGE}" unless Object.hasOwn RENDERERS, format
  text = RENDERERS[format] loadFlow(flowId, values)
  emit text, values.out

module.exports = { RENDERERS, renderTypstData, renderAll }

# Only when run as a script, not when another file requires this one.
# https://nodejs.org/api/modules.html#accessing-the-main-module
run main if require.main is module

# ── REPL examples ────────────────────────────────────────────────────────
# Start a REPL in this folder with `coffee`, then paste:
#
# { RENDERERS, renderAll, renderTypstData } = require './render'
# { loadFlow } = require './_flow'
#
# # 1. The formats, and one of them for a flow in your database
# Object.keys RENDERERS                       # → [ 'html', 'mermaid', 'marp', 'codetour', 'typst' ]
# console.log RENDERERS.mermaid loadFlow 'export'
#
# # 2. The data file the Typst templates read
# JSON.parse(renderTypstData name: 'Demo', steps: []).name   # → 'Demo'
#
# # 3. Every format into a folder (starts typst, mmdc, marp and Chrome if installed)
# renderAll loadFlow('export'), '/tmp/way-render-demo'
#
# From a shell:
#   scripts/render/coffee/render.coffee html "export flow" > export.html
#   way export "export flow" --json | scripts/render/coffee/render.coffee codetour > export.tour
#   scripts/render/coffee/render.coffee all "export flow" --out-dir dist/render
#
# By hand, inside the `typst` folder that `all` writes:
#   typst compile --input flow=flow.json flow.typ flow.pdf
#   typst compile --input flow=flow.json --input detail=titles map.typ overview.svg
#   typst compile --input flow=flow.json --input accent='#7c3aed' flow.typ
