# ──────────────────────────────────────────────────────────────────────────
# Tests for "Render a flow to other formats".
#
# That story is told by separate programs, scripts/render/coffee/*.coffee,
# so its tests are here and not with the big file's. Three parts:
#
#   1. The scenarios        One test per scenario of the feature, named after
#                           it. A renderer is a pure function of the view
#                           `way export <flow> --json` prints, so most tests
#                           build a view with `way.toFlowView` and read the
#                           text that comes back. The scenarios about the
#                           command line run the real scripts.
#   2. The recorded output  Every format, for every input in
#                           tests/golden/render/, byte for byte against what
#                           the TypeScript renderers printed before they went.
#   3. The wrapper          render.coffee: one format, or all of them.
#
#   node --require coffeescript/register --test tests/render.test.coffee
#
# One test starts a browser, so it only runs when asked:
#
#   WAY_DECK_LAYOUT=1 node --require coffeescript/register --test \
#     --test-name-pattern='Every slide fits in a real browser' tests/render.test.coffee
#
# Tests that need `typst` are skipped where it is not installed.
#
# The recorded files cannot be recorded again: the TypeScript is gone. When a
# renderer's output changes on purpose, rewrite the files it touches from the
# CoffeeScript (see the REPL examples at the end) and say so in the commit.
#
# References:
#   • node:test (skip, name patterns):  https://nodejs.org/api/test.html
#   • child_process.spawnSync:          https://nodejs.org/api/child_process.html#child_processspawnsynccommand-args-options
#   • coffeescript/register:            https://coffeescript.org/#nodejs-usage
#   • typst eval / query:               run `typst eval --help`
#   • Marp CLI `--template bare`:       https://github.com/marp-team/marp-cli#template
#   • Headless Chrome `--dump-dom`:     https://developer.chrome.com/docs/chromium/headless
# ──────────────────────────────────────────────────────────────────────────

assert = require 'node:assert/strict'
fs = require 'node:fs'
os = require 'node:os'
path = require 'node:path'
url = require 'node:url'
{ spawnSync } = require 'node:child_process'
{ describe, it } = require 'node:test'
way = require '../src/big'
sqlite = require '../src/sqlite'
{ scenarios } = require './support/features'
{ REPO, WAY, withWorld, runWay } = require './support/world'
codetour = require '../scripts/render/coffee/codetour'
html = require '../scripts/render/coffee/html'
marp = require '../scripts/render/coffee/marp'
mermaid = require '../scripts/render/coffee/mermaid'
render = require '../scripts/render/coffee/render'

SCRIPTS = path.join REPO, 'scripts', 'render', 'coffee'
TEMPLATE_DIR = path.join REPO, 'scripts', 'render', 'templates'
GOLDEN = path.join REPO, 'tests', 'golden', 'render'
# The require hook that lets Node run a .coffee file as it is.
REGISTER = require.resolve 'coffeescript/register'

# ── The flows the tests render ───────────────────────────────────────────
#
# Each is an "aggregate": a flow as its stored rows, the shape `way show
# --json` prints. `way.toFlowView` turns one into the view a renderer reads.

# A real flow captured from this repo with `way add`, plus one hand-written
# note-only step.
FIXTURE = JSON.parse fs.readFileSync path.join(REPO, 'scripts', 'render', 'fixtures', 'flow.json'), 'utf8'
FIXTURE_VIEW = way.toFlowView FIXTURE
# 9: eight code steps and one note.
STEPS = FIXTURE.matches.length

SHA = '548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2'
BOOT_ID = '3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23'

# A stored match, as `way add` writes one: `lines` of code that start at
# line `start`. `hit` is the index of the focal line; -1 makes it a range
# capture, which stores the whole slice as its `line`.
codeMatch = (file, lang, lines, start, hit) ->
  {
    file_path: "/w/#{file}"
    repo_relative_file_path: file
    file_name: path.basename file
    line_no: start + Math.max(0, hit)
    line: if hit < 0 then lines.join '\n' else lines[hit]
    grep_meta: JSON.stringify {
      context_lines: lines
      context_start_line: start
      matched_index_in_context: Math.max(0, hit)
      language: lang
    }
    git_repo_root: 'acme/demo'
    git_commit_sha: SHA
    git_branch: 'main'
  }

# The flow the scenarios speak of: "Boot" on one line, "Query" on a range and
# "Wrap up" with no code. The code stored for "Boot" is lines 2 to 8.
SERVER_BOOT =
  flow:
    id: BOOT_ID
    name: 'Server boot path'
    description: 'From `listen` to the first query.'
    git_repo_root: 'acme/demo'
    git_commit_sha: SHA
    git_branch: 'main'
    updated_at: '2026-01-02 03:04:05'
  matches: [
    {
      step_content: { title: 'Boot', body: 'The server starts **here**.' }
      match: codeMatch 'src/server.ts', 'typescript', [
        "import { createServer } from 'node:http';"
        "import { handle } from './handle.ts';"
        'const PORT = 8080;'
        'createServer(handle).listen(PORT);'
        "console.log('listening');"
        'export const started = Date.now();'
        'export default PORT;'
      ], 2, 3
    }
    {
      step_content: { title: 'Query', body: '' }
      match: codeMatch 'src/q.sql', 'sql', ['SELECT id, name', 'FROM flows;'], 1, -1
    }
    { step_content: { title: 'Wrap up', body: 'That is the whole route.' } }
  ]
BOOT_VIEW = way.toFlowView SERVER_BOOT

# A flow whose every text field tries to break out of its container.
HOSTILE =
  flow: { name: '<script>alert(1)</script> "q"' }
  matches: [
    {
      step_content: { title: 'say "hi" <b> # & `x`', body: '[bad](javascript:alert(1)) <img src=x>' }
      match:
        file_path: '/w/a.ts'
        repo_relative_file_path: 'a.ts'
        line_no: 1
        line: 'const a = "</code><script>";'
    }
  ]

# A step with `total` lines of code that start at line `start`. `hit` is the
# focal index, or -1 for a range. `width` sets how long each line is.
codeStep = (title, body, total, start, hit, width = 30) ->
  lines = ("const v#{i} = #{'x'.repeat width};" for i in [0...total])
  {
    step_content: { title, body }
    match:
      file_path: '/w/src/a.ts'
      repo_relative_file_path: 'src/a.ts'
      line_no: start + Math.max(0, hit)
      line: if hit < 0 then lines.join '\n' else lines[hit]
      grep_meta: JSON.stringify {
        context_lines: lines
        context_start_line: start
        matched_index_in_context: Math.max(0, hit)
        language: 'typescript'
      }
  }

# `count` one-line code steps that visit `files` in turn, round and round.
syntheticFlow = (files, count) ->
  steps = for i in [0...count]
    file = files[i % files.length]
    {
      match:
        file_path: "/w/#{file}"
        repo_relative_file_path: file
        line_no: i + 1
        line: "const step#{i} = #{i};"
      step_content: { title: "Step #{i + 1}", body: if i % 2 then 'A note.' else '' }
    }
  { flow: { name: 'Synthetic' }, matches: steps }

# ── Reading what a renderer printed ──────────────────────────────────────

# How many times `needle` is in `text`, not counting overlaps.
countOf = (text, needle) -> text.split(needle).length - 1

# A deck's slides, in order, without the front matter.
slidesOf = (deck) -> deck.split('\n---\n')[1..]

# The per-slide style that feeds a code panel: its line numbers and focal row.
PANEL_STYLE = /<style scoped>section > pre:last-of-type \{ --gutter: 4\.8em; --ln: "([^"]*)"; --hit: (-?\d+); \}<\/style>/

panelOf = (slide) ->
  found = slide.match PANEL_STYLE
  if found then { numbers: found[1].split('\\A ').map(Number), hit: Number found[2] } else null

# The text of a file, its path given in parts.
textOf = (parts...) -> fs.readFileSync path.join(parts...), 'utf8'

# A recorded file from tests/golden/render/.
golden = (name) -> textOf GOLDEN, name

# ── Running programs ─────────────────────────────────────────────────────

# Run `body` with a scratch folder, then remove it.
withTempDir = (body) ->
  # realpath: on macOS the temp folder is reached through a symlink.
  dir = fs.realpathSync fs.mkdtempSync path.join os.tmpdir(), 'way-render-test-'
  try
    body dir
  finally
    fs.rmSync dir, { recursive: yes, force: yes }

# Run one render script as a program, the way a person runs it. Returns
# { code, stdout, stderr }. `options.input` is piped to its stdin.
# `options.env` is its whole environment, but for PATH, so WAY_BIN is only
# set when a test sets it.
runScript = (script, args, options = {}) ->
  result = spawnSync process.execPath, ['--require', REGISTER, path.join(SCRIPTS, script), args...],
    cwd: options.cwd
    env: { PATH: process.env.PATH, (options.env ? {})... }
    encoding: 'utf8'
    input: options.input ? ''
  throw result.error if result.error
  { code: result.status, stdout: result.stdout, stderr: result.stderr }

# What `runScript` returns for a run that only printed, and for one that
# only failed.
printed = (stdout) -> { code: 0, stdout, stderr: '' }
failed = (stderr) -> { code: 1, stdout: '', stderr }

# True when `name --version` runs.
hasProgram = (name) ->
  result = spawnSync name, ['--version'], { stdio: 'ignore' }
  not result.error and result.status is 0

# Write a stand-in program into `dir`: a shell script. Returns its path.
# Ref: https://pubs.opengroup.org/onlinepubs/9699919799/utilities/sh.html
standIn = (dir, name, body) ->
  file = path.join dir, name
  fs.writeFileSync file, "#!/bin/sh\n#{body}\n", { mode: 0o755 }
  file

# A stand-in `way`: it keeps its arguments in <dir>/args, one a line, then
# prints `viewText` as `way export --json` would.
fakeWay = (dir, viewText) ->
  fs.writeFileSync path.join(dir, 'view.json'), viewText
  standIn dir, 'way', """
    printf '%s\\n' "$@" > '#{dir}/args'
    cat '#{dir}/view.json'
  """

# Put an aggregate's rows in a database, as `way add` and the VS Code
# extension would have.
storeFlow = (db, aggregate) ->
  flow = aggregate.flow
  db.run """
    INSERT INTO flows (id, name, description, git_repo_root, git_commit_sha, git_branch, updated_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  """, [
    flow.id, flow.name, flow.description, flow.git_repo_root, flow.git_commit_sha, flow.git_branch
    flow.updated_at
  ]
  for step, index in aggregate.matches
    { match, step_content: note } = step
    if match
      db.run """
        INSERT INTO matches (id, line, file_path, repo_relative_file_path, file_name, line_no,
                             grep_meta, git_repo_root, git_commit_sha, git_branch)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      """, [
        "match-#{index}", match.line, match.file_path, match.repo_relative_file_path, match.file_name
        match.line_no, match.grep_meta, match.git_repo_root, match.git_commit_sha, match.git_branch
      ]
    if note
      db.run 'INSERT INTO step_contents (id, kind, title, body) VALUES (?, ?, ?, ?)',
        ["note-#{index}", 'note', note.title, note.body]
    db.run """
      INSERT INTO flow_matches (id, flows_id, matches_id, order_index, content_kind, content_id)
      VALUES (?, ?, ?, ?, ?, ?)
    """, [
      "step-#{index}", flow.id, (if match then "match-#{index}" else null), index
      (if note then 'note' else 'match'), (if note then "note-#{index}" else "match-#{index}")
    ]
  return

# A world whose database holds "Server boot path". `body` gets the world and
# the environment to run `way` and the scripts in: that HOME, and the real
# `way` as WAY_BIN.
withServerBoot = (body) ->
  withWorld (world) ->
    way.setUpDatabase {}, world.deps
    storeFlow world.db(), SERVER_BOOT
    body world, { HOME: world.home, WAY_BIN: WAY }

# ── Typst ────────────────────────────────────────────────────────────────

HAS_TYPST = hasProgram 'typst'

# A test that runs the real `typst`: skipped, with the reason, without it.
needsTypst = (body) -> (t) -> if HAS_TYPST then body t else t.skip 'typst is not installed'

# Run typst.coffee on a view, given as JSON text on stdin, with a stand-in
# `typst` in front of the real one. Returns what the stand-in was handed:
#   { args, files, sources, data }   its arguments, the names of the files
#                                    in its folder, their text, and flow.json
handedToTypst = (viewText, env = {}) ->
  withTempDir (dir) ->
    standIn dir, 'typst', """
      printf '%s\\n' "$@" > '#{dir}/args'
      mkdir '#{dir}/seen' && cp ./* '#{dir}/seen/'
    """
    out = path.join dir, 'out.pdf'
    result = runScript 'typst.coffee', ['-', '-o', out],
      input: viewText
      env: { env..., PATH: "#{dir}#{path.delimiter}#{process.env.PATH}" }
    assert.deepEqual result, printed "#{out}\n"
    files = fs.readdirSync(path.join dir, 'seen').sort()
    sources = {}
    sources[name] = textOf dir, 'seen', name for name in files
    {
      args: textOf(dir, 'args').trimEnd().split '\n'
      files
      sources
      data: JSON.parse sources['flow.json']
    }

# Run the real `typst` in `cwd`. Returns { ok, out, err }.
runTypst = (cwd, args) ->
  result = spawnSync 'typst', args, { cwd, encoding: 'utf8' }
  { ok: not result.error and result.status is 0, out: result.stdout, err: result.stderr }

# Run `body` with a scratch folder that holds the view as flow.json and
# every Typst template beside it.
withTypstDir = (view, body) ->
  withTempDir (dir) ->
    fs.writeFileSync path.join(dir, 'flow.json'), render.renderTypstData view
    for name in fs.readdirSync(TEMPLATE_DIR) when name.endsWith '.typ'
      fs.copyFileSync path.join(TEMPLATE_DIR, name), path.join(dir, name)
    body dir

# The route map's own account of where it drew things, all lengths in pt:
#   { width, height, 'card-width', cols,
#     cards: [{ x, y, h, visit, row }], boxes: [{ x, y, w, h, file }],
#     wires: [[[x, y], …], …] }
# templates/map.typ publishes it as `<layout>` metadata. `typst eval` is the
# current command to read it; older Typst only has `typst query`.
mapLayout = (dir, inputs = []) ->
  flags = ['flow=flow.json', inputs...].flatMap (pair) -> ['--input', pair]
  asked = runTypst dir, ['eval', 'query(<layout>).first().value', '--in', 'map.typ', flags...]
  unless asked.ok
    asked = runTypst dir, ['query', 'map.typ', '<layout>', '--field', 'value', '--one', flags...]
  assert.ok asked.ok, asked.err
  JSON.parse asked.out

# Two rectangles { x0, y0, x1, y1 } share some area. Touching edges do not.
overlaps = (a, b) -> a.x0 < b.x1 and b.x0 < a.x1 and a.y0 < b.y1 and b.y0 < a.y1

# The straight line p→q, up and down or across, passes through the inside of
# `r`. Touching an edge, where arrows start and end, does not count.
cutsThrough = (p, q, r, eps = 0.5) ->
  x0 = Math.min p[0], q[0]
  x1 = Math.max p[0], q[0]
  y0 = Math.min p[1], q[1]
  y1 = Math.max p[1], q[1]
  x0 < r.x1 - eps and x1 > r.x0 + eps and y0 < r.y1 - eps and y1 > r.y0 + eps

# The promises templates/map.typ makes about any flow, at any `cols`. These
# stand in, without looking, for "the diagram is tidy".
assertTidyMap = (layout, steps, label) ->
  wide = layout['card-width']
  rects = ({ x0: card.x, y0: card.y, x1: card.x + wide, y1: card.y + card.h } for card in layout.cards)
  assert.equal rects.length, steps, "#{label}: one card per step"
  assert.equal layout.wires.length, Math.max(0, steps - 1), "#{label}: one arrow per hop"

  for rect, i in rects
    fits = rect.x1 <= layout.width + 0.01 and rect.y1 <= layout.height + 0.01
    assert.ok rect.x0 >= 0 and rect.y0 >= 0 and fits, "#{label}: card #{i + 1} inside the picture"
    for other, j in rects when j > i
      assert.ok not overlaps(rect, other), "#{label}: cards #{i + 1} and #{j + 1} overlap"

  for wire, hop in layout.wires
    source = rects[hop]
    target = rects[hop + 1]
    [startX, startY] = wire[0]
    [endX, endY] = wire[wire.length - 1]
    # An arrow leaves the card before it from its bottom or right edge…
    leaves = Math.abs(startY - source.y1) < 0.01 or Math.abs(startX - source.x1) < 0.01
    assert.ok leaves, "#{label}: arrow #{hop + 1} start"
    # …and lands on the next card's top or left edge, or, when the map reads
    # top to bottom, on the top edge of the box that holds the next card.
    box = layout.boxes[layout.cards[hop + 1].visit]
    lands = Math.abs(endY - target.y0) < 0.01 or Math.abs(endX - target.x0) < 0.01
    assert.ok lands or Math.abs(endY - box.y) < 0.01, "#{label}: arrow #{hop + 1} end"
    for k in [1...wire.length] by 1
      p = wire[k - 1]
      q = wire[k]
      assert.ok p[0] is q[0] or p[1] is q[1], "#{label}: arrow #{hop + 1} has a slanted piece"
      for rect, i in rects
        assert.ok not cutsThrough(p, q, rect), "#{label}: arrow #{hop + 1} runs through card #{i + 1}"

  # The route only moves forward: rows never go back up.
  for card, i in layout.cards when i > 0
    assert.ok card.row >= layout.cards[i - 1].row, "#{label}: row order"
  return

# ── The deck in a browser ────────────────────────────────────────────────
#
# The deck's CSS leans on Marp internals: the renamed `pre` element, the
# wrapper that shrinks wide code, the page-number attribute behind the badge.
# Reading the deck's text cannot show whether those still line up. So one
# test builds a worst-case deck with Marp CLI, loads it in headless Chrome
# and reads positions back as numbers (tests/render_deck_measure.js). No
# screenshot is taken and no window is shown.

# A Chromium-family browser: $CHROME_PATH, else the usual macOS installs.
findChrome = ->
  candidates = [
    process.env.CHROME_PATH ? ''
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
    '/Applications/Chromium.app/Contents/MacOS/Chromium'
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge'
  ]
  for candidate in candidates
    return candidate if candidate and fs.existsSync(candidate) and fs.statSync(candidate).isFile()
  null

# A deck of 30 steps made to be hard to fit.
stressDeck = ->
  wordsOf = (n) -> ("word#{i}" for i in [0...n]).join ' '
  steps = [
    # Lines far too wide for a slide: Marp shrinks this panel.
    codeStep 'Wide lines', 'Short note.', 10, 9990, 4, 170
    # A note and code that cannot share a slide.
    codeStep 'Long note', [wordsOf(60), '', wordsOf(60), '', "- #{wordsOf 20}"].join('\n'), 40, 100, 30
    codeStep "A long title #{wordsOf 14}", wordsOf(30), 30, 1, 0
    codeStep 'Range', '', 25, 500, -1
    codeStep 'Markup <b> [x] *y*', 'A `code` span, **bold**, <i> and <!-- not a comment -->.', 33, 70, 32
    codeStep 'Note with code', 'Before.\n\n```sh\necho one\necho two\n```\n\nAfter.', 20, 10, 10
    { step_content: { title: 'Note only', body: 'No code here.\n\n```sh\necho three\n```' } }
  ]
  # Enough steps for three route slides.
  steps.push codeStep("Filler step #{i + 8} #{wordsOf 4}", 'Note.', 3, 1, 1) for i in [0...23]
  marp.renderMarp way.toFlowView
    flow: { name: 'Stress "deck" <b>', description: wordsOf 20 }
    matches: steps

# The measurements the probe left in the page, read out of the printed DOM.
readMeasurements = (dom) ->
  opener = '<pre id="measure">'
  at = dom.lastIndexOf opener
  assert.ok at >= 0, 'the probe wrote no measurements'
  text = dom.slice at + opener.length, dom.indexOf('</pre>', at)
  # A text node is printed with these three entities; `&` goes last.
  JSON.parse text.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&')

# Build `deck` with Marp CLI and measure every slide in headless Chrome.
# Returns one row per slide, in slide px: see tests/render_deck_measure.js.
measureDeck = (deck, chrome) ->
  withTempDir (dir) ->
    fs.writeFileSync path.join(dir, 'deck.md'), deck
    # `--template bare` lays every slide out at once. stdin is closed on
    # purpose: Marp CLI waits on an open, non-terminal stdin.
    built = spawnSync 'marp', ['deck.md', '--template', 'bare', '-o', 'deck.html'],
      { cwd: dir, stdio: ['ignore', 'ignore', 'pipe'], encoding: 'utf8' }
    assert.equal built.status, 0, built.stderr
    probe = textOf __dirname, 'render_deck_measure.js'
    page = textOf dir, 'deck.html'
    assert.ok page.includes '</body>'
    # A function as the replacement, so `$` in the script is not read as a pattern.
    probed = page.replace '</body>', -> "<script>#{probe}</script></body>"
    fs.writeFileSync path.join(dir, 'probe.html'), probed
    shown = spawnSync chrome, [
      '--headless=new'
      # A throwaway profile, so this never touches a Chrome that is open.
      "--user-data-dir=#{path.join dir, 'profile'}"
      '--window-size=1280,800'
      # Let the page's timers run before the DOM is printed.
      '--virtual-time-budget=5000'
      '--dump-dom'
      url.pathToFileURL(path.join dir, 'probe.html').href
    ], { stdio: ['ignore', 'pipe', 'ignore'], encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 }
    readMeasurements shown.stdout ? ''

# Every promise the deck's CSS makes about layout, checked on one measured
# slide. The numbers mirror the geometry at the top of marp.coffee: content
# area 64 to 1216 across and 62 to 668 down; badge 44 by 44; code line 24.
assertTidySlide = (m) ->
  at = "slide #{m.page}"
  assert.ok m.bottom <= 668.5, "#{at}: content runs to y=#{m.bottom}, past 668"
  assert.ok m.right <= 1216.5, "#{at}: content runs to x=#{m.right}, past 1216"
  assert.deepEqual m.strays, [], "#{at}: flow text became an element"
  for block in m.plain
    assert.ok block.numbers in ['""', 'none'], "#{at}: note code shows #{block.numbers}"
    assert.equal block.pad, '20px', "#{at}: note code has a gutter"
  if m.pag is null
    assert.equal m.badge, null, "#{at}: badge on an unnumbered slide"
  else
    badge = { content: "\"#{m.pag}\"", left: '64px', top: '62px', width: '44px', height: '44px' }
    assert.deepEqual m.badge, badge, "#{at}: badge"
    # The title's first line starts level with the badge.
    assert.equal m.titleY, 62, "#{at}: title"
    assert.equal m.pager, "\"#{m.pag} / #{m.total}\"", "#{at}: pager"
  panel = m.panel
  return unless panel
  assert.equal panel.numbers.slice(1, -1).split('\\a ').length, panel.lines, "#{at}: one number per line"
  assert.deepEqual [panel.lineHeight, panel.numbersLineHeight], [24, '24px'], "#{at}: line heights"
  for line, centre of panel.centres
    # Text row i sits in band i, even when Marp shrank the code.
    assert.ok Math.abs(centre - (Number(line) + 0.5)) < 0.1, "#{at}: line #{line} at #{centre}"
  assert.equal panel.band.split(', ')[0], "0px #{panel.hit * 24}px", "#{at}: highlight band"
  assert.ok -1 <= panel.hit < panel.lines, "#{at}: highlight on row #{panel.hit} of #{panel.lines}"
  # The code fills the panel, edge to edge inside its 1px border.
  fills = Math.abs(panel.width - 1150) < 1 and panel.x is 65
  assert.ok fills, "#{at}: code box x=#{panel.x} w=#{panel.width}"
  assert.equal panel.background, 'rgb(243, 241, 235)', "#{at}: panel colour"

# ── 1. The scenarios ─────────────────────────────────────────────────────

scenarios 'Render a flow to other formats',

  # ── Every renderer reads the exported view ──────────────────────────────

  'Render a flow named by id or name': ->
    withWorld (world) ->
      # The database is not the one in HOME, so only --db can find it.
      alt = path.join world.home, 'alt', 'way.db'
      fs.mkdirSync path.dirname alt
      runWay ['init', '--db', alt], { env: { HOME: world.home } }
      storeFlow sqlite.openDatabase(alt), SERVER_BOOT
      exported = runWay ['export', 'Server boot', '--json', '--db', alt]
      assert.deepEqual JSON.parse(exported.stdout), BOOT_VIEW

      # WAY_BIN names the real `way`. Part of the name finds the flow, and so does its id.
      real = { env: { WAY_BIN: WAY } }
      byName = runScript 'html.coffee', ['Server boot', '--db', alt], real
      assert.deepEqual byName, printed html.renderHtml BOOT_VIEW
      assert.deepEqual runScript('html.coffee', [BOOT_ID, '--db', alt], real), byName

      # What the script runs, seen by a stand-in that keeps its arguments.
      withTempDir (dir) ->
        seen = -> textOf dir, 'args'
        stand = { env: { WAY_BIN: fakeWay dir, exported.stdout } }
        named = runScript 'html.coffee', ['Server boot', '--db', '/work/alt/way.db'], stand
        assert.deepEqual named, byName
        assert.equal seen(), 'export\nServer boot\n--json\n--db\n/work/alt/way.db\n'
        # With no WAY_BIN the program run is the `way` on PATH.
        onPath = runScript 'html.coffee', [BOOT_ID],
          { env: { PATH: "#{dir}#{path.delimiter}#{process.env.PATH}" } }
        assert.deepEqual onPath, byName
        assert.equal seen(), "export\n#{BOOT_ID}\n--json\n"

  'Render a flow piped in': ->
    withServerBoot (world, env) ->
      exported = runWay(['export', 'Server boot', '--json'], { env }).stdout
      # WAY_BIN names no program, so a script that ran `way` now would fail.
      noWay = { WAY_BIN: path.join world.home, 'no-such-way' }
      texts = { 'html.coffee': html.renderHtml(BOOT_VIEW), 'marp.coffee': marp.renderMarp(BOOT_VIEW) }
      for script, text of texts
        named = runScript script, ['Server boot'], { env }
        assert.deepEqual named, printed(text), script
        assert.deepEqual runScript(script, ['-'], { input: exported, env: noWay }), named, script
      # typst.coffee prints no text to compare, so compare what it hands to Typst.
      assert.deepEqual handedToTypst(exported, noWay).data, JSON.parse exported

  'Write to a file with -o': ->
    withServerBoot (world, env) ->
      saved = runScript 'marp.coffee', ['Server boot', '-o', 'deck.md'], { cwd: world.home, env }
      assert.deepEqual saved, printed ''
      assert.equal textOf(world.home, 'deck.md'), marp.renderMarp BOOT_VIEW

  'The flow cannot be found': ->
    withServerBoot (world, env) ->
      # `way` says why on stderr and exits with status 1; the script passes both on.
      assert.deepEqual runWay(['export', 'x', '--json'], { env }), failed 'Error: No flow found matching "x"\n'
      missing = runScript 'typst.coffee', ['x'], { env }
      assert.deepEqual missing, failed 'typst.coffee: Error: No flow found matching "x"\n'

  'way is not installed': ->
    withTempDir (empty) ->
      # No WAY_BIN, and a PATH with nothing on it.
      result = runScript 'html.coffee', ['x'], { env: { PATH: empty } }
      assert.deepEqual result, failed 'html.coffee: cannot find `way` (install waystation, or set WAY_BIN)\n'
      # A WAY_BIN that names no program fails the same way, under its own name.
      nope = path.join empty, 'nope'
      named = runScript 'html.coffee', ['x'], { env: { WAY_BIN: nope } }
      assert.deepEqual named, failed "html.coffee: cannot find `#{nope}` (install waystation, or set WAY_BIN)\n"

  'Arguments that cannot be read': ->
    # --help is not a failure: the usage goes to stdout.
    help = runScript 'marp.coffee', ['--help']
    assert.deepEqual [help.code, help.stderr], [0, '']
    assert.match help.stdout, /^marp\.coffee — .*\n\nUSAGE\n/
    # No flow named: one line that says so, then the usage, all on stderr.
    none = runScript 'marp.coffee', []
    assert.deepEqual none, failed "marp.coffee: expected exactly one <flowId>\n\n#{help.stdout}"
    # A value that is not allowed.
    bad = runScript 'html.coffee', ['-', '--paper', 'B5'], { input: golden 'empty.view.json' }
    assert.deepEqual bad, failed 'html.coffee: --paper must be A4 or Letter, not B5\n'

  'Input that is not the exported view': ->
    withServerBoot (world, env) ->
      # `way show --json` prints the stored rows, not the view.
      shown = runWay ['show', 'Server boot', '--json'], { env }
      assert.equal JSON.parse(shown.stdout).matches.length, 3
      rows = runScript 'html.coffee', ['-'], { input: shown.stdout }
      assert.deepEqual rows, failed 'html.coffee: expected render-ready JSON: use `way export <flow> --json`\n'
      junk = runScript 'marp.coffee', ['-'], { input: 'not json' }
      assert.deepEqual junk, failed 'marp.coffee: the flow is not valid JSON\n'

  # ── HTML is one self-contained page ─────────────────────────────────────

  'One section and one rail link per step': ->
    page = html.renderHtml BOOT_VIEW
    for n in [1..3]
      assert.ok page.includes("id=\"step-#{n}\""), "section #{n}"
      assert.ok page.includes("href=\"#step-#{n}\""), "rail link #{n}"
    # "Wrap up" has no code, and the range "Query" has no focal line.
    assert.equal countOf(page, '<details class="code'), 2
    assert.equal countOf(page, 'class="ln hit"'), 1
    assert.ok page.includes '<span class="ln hit" data-n="5">'
    # Self-contained: no script, and no stylesheet or image to fetch.
    assert.equal countOf(page, tag), 0, tag for tag in ['<script', '<link', '<img']

    # The same on the nine-step fixture: eight code steps, four of them single lines.
    fixturePage = html.renderHtml FIXTURE_VIEW
    for n in [1..STEPS]
      assert.ok fixturePage.includes("id=\"step-#{n}\""), "fixture section #{n}"
      assert.ok fixturePage.includes("href=\"#step-#{n}\""), "fixture rail link #{n}"
    assert.equal countOf(fixturePage, '<details class="code'), STEPS - 1
    assert.equal countOf(fixturePage, 'class="ln hit"'), 4
    assert.equal countOf(fixturePage, tag), 0, tag for tag in ['<script', '<link', '<img']

  'Hostile text is escaped': ->
    page = html.renderHtml way.toFlowView HOSTILE
    assert.ok page.includes '&lt;script&gt;alert(1)&lt;/script&gt;'
    assert.equal countOf(page, tag), 0, tag for tag in ['<script', '<img', '<b>']
    # The unsafe link is dropped: its text stays, as text.
    assert.equal countOf(page, 'href="javascript:'), 0

  'Code is coloured by language': ->
    coloured = '<span class="k">const</span> a = <span class="s">&quot;b&quot;</span>; ' +
      '<span class="c">// c</span>'
    assert.equal html.highlightLines(['const a = "b"; // c'], 'typescript')[0], coloured
    # A language the page does not know is only escaped.
    assert.equal html.highlightLines(['a < b'], 'text')[0], 'a &lt; b'

    match = codeMatch 'src/a.ts', 'typescript', ['const a = "b"; // c'], 1, 0
    view = way.toFlowView { matches: [{ match }] }
    assert.ok html.renderHtml(view).includes "<span class=\"ln hit\" data-n=\"1\">#{coloured}</span>"
    plain = html.renderHtml view, { highlight: no }
    # Uncoloured, the whole code block is the one row of escaped text.
    assert.equal plain.match(/<pre><code>(.*)<\/code><\/pre>/)[1],
      '<span class="ln hit" data-n="1">const a = &quot;b&quot;; // c</span>'
    # --no-highlight is that option, from the command line.
    flagged = runScript 'html.coffee', ['-', '--no-highlight'], { input: JSON.stringify view }
    assert.deepEqual flagged, printed plain

  'The page prints to paper': ->
    page = html.renderHtml BOOT_VIEW
    # Fills (badges, code panels) are asked to print even with backgrounds off.
    assert.ok page.includes 'print-color-adjust:exact'
    # The dark colours are for screens only, so a dark-mode browser still prints dark on white.
    assert.ok page.includes '@media screen and (prefers-color-scheme:dark)'
    assert.equal countOf(page, '@media (prefers-color-scheme:dark)'), 0
    # Paper size, and a footer that counts pages.
    assert.ok page.includes '@page{size:A4;'
    assert.ok page.includes 'counter(page) " / " counter(pages)'
    assert.ok html.renderHtml(BOOT_VIEW, { paper: 'Letter' }).includes '@page{size:Letter;'
    # Both code blocks are short enough to be kept whole on a sheet…
    assert.equal countOf(page, 'class="code keep"'), 2
    assert.equal countOf(html.renderHtml(FIXTURE_VIEW), 'class="code keep"'), STEPS - 1
    # …and so is one of 30 lines. A longer one may split, or it would strand
    # a half-empty page.
    blockOf = (lines) ->
      html.renderHtml way.toFlowView matches: [
        match:
          file_path: '/w/a.ts'
          repo_relative_file_path: 'a.ts'
          line_no: 1
          line: 'x'
          grep_meta: { context_lines: ("l#{i}" for i in [0...lines]) }
      ]
    assert.equal countOf(blockOf(30), 'class="code keep"'), 1
    assert.equal countOf(blockOf(31), 'class="code keep"'), 0
    assert.equal countOf(blockOf(31), '<details class="code" open>'), 1

  'A flow name cannot break the print footer': ->
    assert.equal html.cssString('a "q" \\ </style>\nb'), 'a \\"q\\" \\\\ \\3c /style> b'
    pageNamed = (name) -> html.renderHtml way.toFlowView { flow: { name } }
    footerOf = (page) -> page.match(/@bottom-center\{content:"(.*)  \\b7  "/)[1]
    assert.equal footerOf(pageNamed 'a "q" \\ </style>'), 'a \\"q\\" \\\\ \\3c /style>'
    assert.equal footerOf(pageNamed 'two\nlines'), 'two lines'
    # The one `</style>` on the page is the one that ends its own style.
    assert.equal countOf(pageNamed('a "q" \\ </style>'), '</style>'), 1
    assert.equal countOf(html.renderHtml(way.toFlowView HOSTILE), '</style>'), 1

  # ── Marp is one slide per step ──────────────────────────────────────────

  'Title, route, then steps': ->
    deck = marp.renderMarp BOOT_VIEW
    assert.ok deck.startsWith '---\nmarp: true\n'
    slides = slidesOf deck
    assert.equal slides.length, 5
    assert.ok slides[0].includes '# Server boot path'
    assert.ok slides[1].includes '## Route'
    assert.deepEqual (slide.match(/^## (.*)$/m)[1] for slide in slides[2..]), ['Boot', 'Query', 'Wrap up']
    # The title and route slides are left out of the page count, so the page
    # number Marp puts on a step's slide, drawn as its badge, is the step's number.
    assert.ok deck.includes '\npaginate: true\n'
    skips = (slide.includes('<!-- _paginate: skip -->') for slide in slides)
    assert.deepEqual skips, [yes, yes, no, no, no]
    # No slide transition: slides cut straight from one to the next.
    assert.ok not deck.includes '\ntransition:'
    # A fence must be longer than any run of backticks in the code it holds.
    assert.equal marp.fenceFor('plain'), '```'
    assert.equal marp.fenceFor("md += '```' + lang;"), '````'

    # The same on the nine-step fixture, whose step 7 holds ``` in its code.
    fixtureDeck = marp.renderMarp FIXTURE_VIEW
    fixtureSlides = slidesOf fixtureDeck
    assert.equal fixtureSlides.length, 1 + 1 + STEPS
    assert.equal (slide.includes('<!-- _paginate: skip -->') for slide in fixtureSlides).indexOf(no), 2
    assert.ok fixtureDeck.includes '````typescript\n'

  'The route links to every slide': ->
    slides = slidesOf marp.renderMarp BOOT_VIEW
    route = [
      '1. [Boot](#3) `src/server.ts:5`'
      '2. [Query](#4) `src/q.sql:1-2`'
      '3. [Wrap up](#5)'
    ]
    assert.ok slides[1].includes "## Route\n\n#{route.join '\n'}\n"
    # Marp gives each slide its place in the deck as an id, counting from 1:
    # the title is slide 1 and the route slide 2, so "#3" is the first step.
    assert.ok slides[3 - 1].includes '## Boot'

    fixtureSlides = slidesOf marp.renderMarp FIXTURE_VIEW
    for step, i in FIXTURE_VIEW.steps
      link = fixtureSlides[1].match new RegExp "^#{step.n}\\. \\[.*\\]\\(#(\\d+)\\)", 'm'
      assert.equal Number(link?[1]), 3 + i, "route entry #{step.n}"
      assert.ok fixtureSlides[3 + i - 1].includes("## #{step.title}"), "slide #{3 + i} is step #{step.n}"

    # A flow of one step needs no route: a title slide and one step slide.
    one = slidesOf marp.renderMarp way.toFlowView { flow: { name: 'One' }, matches: FIXTURE.matches[...1] }
    assert.equal one.length, 2
    assert.ok not one.join('\n').includes '## Route'

  'A code panel shows line numbers and the focal row': ->
    [boot, query, wrapUp] = slidesOf(marp.renderMarp BOOT_VIEW)[2..]
    style = '<style scoped>section > pre:last-of-type { --gutter: 4.8em; ' +
      '--ln: "2\\A 3\\A 4\\A 5\\A 6\\A 7\\A 8"; --hit: 3; }</style>'
    assert.ok boot.includes style
    assert.ok boot.indexOf(style) < boot.indexOf('```typescript\n'), 'the style stands above the code'
    # One number per code row; row 3, counting from 0, is line 5.
    assert.deepEqual panelOf(boot), { numbers: [2, 3, 4, 5, 6, 7, 8], hit: 3 }
    # A range has no focal row, and a step with no code has no such style.
    assert.deepEqual panelOf(query), { numbers: [1, 2], hit: -1 }
    assert.equal panelOf(wrapUp), null

    fixtureSlides = slidesOf marp.renderMarp FIXTURE_VIEW
    for step, i in FIXTURE_VIEW.steps
      panel = panelOf fixtureSlides[2 + i]
      unless step.lines.length
        assert.equal panel, null, "step #{step.n} has no code"
        continue
      assert.ok panel, "step #{step.n} has a panel style"
      # One number per code line shown, counting up by one.
      fence = fixtureSlides[2 + i].match /\n(`{3,})\w*\n([\s\S]*?)\n\1(?:\n|$)/
      assert.equal panel.numbers.length, fence[2].split('\n').length, "step #{step.n} numbers"
      assert.equal number, panel.numbers[0] + k, "step #{step.n} counts up" for number, k in panel.numbers
      if step.hitIndex >= 0
        # The marked row is the line the step points at.
        assert.equal panel.numbers[panel.hit], step.line, "step #{step.n} focal line"
      else
        assert.deepEqual [panel.hit, panel.numbers[0]], [-1, step.line], "step #{step.n} range"
    # Step 5 is a 16-line range: trimmed to 14, and the header says so.
    assert.ok fixtureSlides[2 + 4].includes 'showing 14 of 16 lines'

  'A long listing is trimmed around the focal line': ->
    # 40 lines from line 100 on; index 30 is line 130.
    trim = (step) -> way.toFlowView { flow: { name: 'Trim' }, matches: [step] }
    deck = marp.renderMarp trim codeStep 'T', 'Note.', 40, 100, 30
    panel = panelOf slidesOf(deck)[1]
    assert.equal panel.numbers.length, 14
    assert.equal panel.numbers[panel.hit], 130
    assert.ok deck.includes 'showing 14 of 40 lines'
    short = marp.renderMarp trim(codeStep 'T', '', 40, 100, 30), { maxLines: 6 }
    assert.equal panelOf(slidesOf(short)[1]).numbers.length, 6

  'A long note moves its code to a second slide': ->
    # A long note leaves room for fewer code rows; a very long one for none.
    assert.equal marp.codeBudget({ title: 'T', body: '' }, 14), 14
    assert.equal marp.codeBudget({ title: 'T', body: 'x'.repeat(84 * 8) }, 14), 10
    assert.ok marp.codeBudget({ title: 'T', body: 'x'.repeat(84 * 16) }, 14) < 4

    longNote = ("Line #{i} #{'word '.repeat 14}" for i in [0...16]).join '\n\n'
    slides = slidesOf marp.renderMarp way.toFlowView
      flow: { name: 'Split' }
      matches: [codeStep('First', longNote, 10, 1, 4), codeStep('Second', 'Short.', 5, 50, 2)]
    # Title, route, the note of "First", the code of "First", then "Second".
    assert.equal slides.length, 5
    assert.deepEqual [panelOf(slides[2]), panelOf(slides[3]).hit], [null, 4]
    # `hold` repeats the page number, so both slides show badge 1.
    assert.deepEqual (slide.includes('<!-- _paginate: hold -->') for slide in slides), [no, no, no, yes, no]
    assert.ok slides[2].includes('## First') and slides[3].includes('## First')
    # "Second" moved along one slide, and the route follows it.
    assert.ok slides[1].includes('[First](#3)') and slides[1].includes('[Second](#5)')

  'Flow text cannot become markup': ->
    assert.equal marp.noHtml('a <b> `Map<K, V>` <i>'), 'a &lt;b> `Map<K, V>` &lt;i>'
    assert.equal marp.noHtml('<!-- _class: x -->\n```html\n<p>\n```\n<style>'),
      ['&lt;!-- _class: x -->', '```html', '<p>', '```', '&lt;style>'].join '\n'

    slides = slidesOf marp.renderMarp way.toFlowView HOSTILE
    for slide in slides
      # Code keeps its angle brackets. Everything else must have none that
      # opens a tag. Marp's own comments and `<style scoped>` are the deck's.
      prose = slide
        .replace /\n(`{3,})\w*\n[\s\S]*?\n\1(?=\n|$)/g, ''
        .replace /<!-- _\w+: .*? -->|<style scoped>.*?<\/style>/g, ''
      assert.ok not /<[a-zA-Z!\/]/.test(prose), prose
    assert.ok slides[1].includes '## say "hi" &lt;b> # & `x`'

  'Every slide fits in a real browser': (t) ->
    unless process.env.WAY_DECK_LAYOUT is '1'
      return t.skip 'set WAY_DECK_LAYOUT=1 to measure the deck in a browser'
    chrome = findChrome()
    return t.skip 'no Chromium browser found (set CHROME_PATH)' unless chrome
    return t.skip 'marp (Marp CLI) is not installed' unless hasProgram 'marp'
    measured = measureDeck stressDeck(), chrome

    # A title slide, 3 route slides, and 30 steps, one of them on two slides.
    assert.equal measured.length, 1 + 3 + 30 + 1
    assert.deepEqual (m.pag for m in measured[0...4]), [null, null, null, null]
    # The step on two slides shows page 2 twice; the count still ends at 30.
    assert.deepEqual (m.pag for m in measured[4...8]), ['1', '2', '2', '3']
    last = measured[measured.length - 1]
    assert.deepEqual [last.pag, last.total], ['30', '30']
    assert.equal measured[0].background, 'rgb(250, 249, 246)'
    # The probe really saw the hard cases, so the checks below are not empty.
    assert.ok measured[4].panel and measured[4].panel.shrink < 0.9, 'wide code was shrunk'
    assert.equal (m for m in measured when m.plain.length > 0).length, 2
    assert.equal (m for m in measured when m.panel).length, 29
    assertTidySlide m for m in measured
    return

  # ── Typst sets a PDF ────────────────────────────────────────────────────

  'Every step has every key': ->
    handed = handedToTypst JSON.stringify BOOT_VIEW
    # Typst is run on a template that is the same for every flow. The flow
    # goes in beside it as a data file: no Typst source is written from it.
    assert.deepEqual handed.args[0...4], ['compile', '--input', 'flow=flow.json', 'flow.typ']
    assert.deepEqual handed.files, ['flow.json', 'flow.typ', 'lib.typ']
    for name in ['flow.typ', 'lib.typ']
      assert.equal handed.sources[name], textOf(TEMPLATE_DIR, name), name
    assert.deepEqual handed.data, BOOT_VIEW
    keys = Object.keys(handed.data.steps[0]).sort()
    assert.deepEqual Object.keys(step).sort(), keys, step.title for step in handed.data.steps
    # A value that is not known is null, never left out.
    assert.deepEqual [handed.data.steps[2].title, handed.data.steps[2].ref], ['Wrap up', null]

    # The same on the nine-step fixture, and it is the data the TypeScript handed over.
    recorded = handedToTypst(golden 'fixture.view.json').data
    assert.equal JSON.stringify(recorded, null, 2) + '\n', golden 'fixture.typst.json'
    fixtureKeys = Object.keys(recorded.steps[0]).sort()
    assert.deepEqual Object.keys(step).sort(), fixtureKeys, step.title for step in recorded.steps
    assert.equal recorded.steps[STEPS - 1].ref, null

  'Every template compiles': needsTypst ->
    withTypstDir FIXTURE_VIEW, (dir) ->
      builds = [['flow.typ', 'flow.pdf'], ['cards.typ', 'card-{0p}.svg'], ['map.typ', 'map.svg']]
      for [template, out] in builds
        built = runTypst dir, ['compile', '--input', 'flow=flow.json', template, out]
        assert.ok built.ok, "#{template}: #{built.err}"
        # Typst prints its warnings on stderr even when it succeeds.
        assert.equal built.err.trim(), '', "#{template} compiled with warnings"
      assert.equal fs.readFileSync(path.join(dir, 'flow.pdf')).subarray(0, 5).toString(), '%PDF-'
      # One card per step.
      assert.equal (name for name in fs.readdirSync(dir) when /^card-\d+\.svg$/.test name).length, STEPS
      assert.ok fs.statSync(path.join dir, 'map.svg').size > 0

  'The map is tidy at every size': needsTypst ->
    withTypstDir FIXTURE_VIEW, (dir) ->
      # Rows, asked for by name: the full map is one column unless told.
      base = mapLayout dir, ['cols=3']
      assert.equal base.cols, 3
      # Seven boxes for nine cards: six files, two of them visited twice in a
      # row (steps 4 and 5, steps 6 and 7), and the note at the end.
      assert.equal base.boxes.length, 7
      assert.deepEqual [base.cards[3].visit, base.cards[4].visit], [3, 3]
      assert.equal base.boxes[6].file, null
      assertTidyMap base, STEPS, 'cols=3'
      for inputs in [['cols=1'], ['cols=2'], ['cols=5'], ['detail=titles'], ['detail=notes', 'cols=2']]
        assertTidyMap mapLayout(dir, inputs), STEPS, inputs.join ' '
      return

  'The map reads top to bottom': needsTypst ->
    withTypstDir FIXTURE_VIEW, (dir) ->
      layout = mapLayout dir
      assert.equal layout.cols, 1
      assertTidyMap layout, STEPS, 'default'
      # One column: every card has the same left edge…
      assert.equal new Set(card.x for card in layout.cards).size, 1
      # …each one starts below the end of the one before it…
      for card, i in layout.cards when i > 0
        before = layout.cards[i - 1]
        assert.ok card.y > before.y + before.h, "card #{i + 1} is not below card #{i}"
      # …and every arrow is one straight line that points down.
      for wire in layout.wires
        assert.equal wire.length, 2
        assert.equal wire[0][0], wire[1][0]
        assert.ok wire[1][1] > wire[0][1]
      assert.ok layout.height > layout.width
      # The lighter detail levels still wrap into rows, unless `cols` says otherwise.
      assert.equal mapLayout(dir, ['detail=titles']).cols, 4
      assert.equal mapLayout(dir, ['detail=notes']).cols, 3
      assert.equal mapLayout(dir, ['detail=titles', 'cols=1']).cols, 1

  'A revisited file gets a second box': needsTypst ->
    withTypstDir way.toFlowView(syntheticFlow ['a.ts', 'b.ts'], 7), (dir) ->
      layout = mapLayout dir, ['cols=3']
      visited = ['a.ts', 'b.ts', 'a.ts', 'b.ts', 'a.ts', 'b.ts', 'a.ts']
      assert.deepEqual (box.file for box in layout.boxes), visited
      # Each step goes into the box after the last one: no arrow runs back.
      assert.deepEqual (card.visit for card in layout.cards), [0..6]
      assertTidyMap layout, 7, 'revisits'

  'Empty and one-step flows compile': needsTypst ->
    withTypstDir way.toFlowView({ flow: { name: 'Empty' }, matches: [] }), (dir) ->
      built = runTypst dir, ['compile', '--input', 'flow=flow.json', 'map.typ', 'map.svg']
      assert.ok built.ok, built.err
    withTypstDir way.toFlowView(syntheticFlow ['a.ts'], 1), (dir) ->
      # One card, and so no arrow.
      assertTidyMap mapLayout(dir), 1, 'one step'

  'Write a PDF': needsTypst ->
    isPdf = (file) -> fs.readFileSync(file).subarray(0, 5).toString() is '%PDF-'
    withServerBoot (world, env) ->
      target = path.join world.home, 'boot.pdf'
      saved = runScript 'typst.coffee', ['Server boot', '-o', 'boot.pdf'], { cwd: world.home, env }
      # The PDF is not printed; the one line on stdout says where it went.
      assert.deepEqual saved, printed "#{target}\n"
      assert.ok isPdf target
      # With no -o the PDF is named after the flow, in the folder the script is run from.
      byFlow = path.join world.home, 'server-boot-path.pdf'
      named = runScript 'typst.coffee', ['Server boot'], { cwd: world.home, env }
      assert.deepEqual named, printed "#{byFlow}\n"
      assert.ok isPdf byFlow
      # A flow with every kind of text in it sets as well, from a pipe.
      tricky = path.join world.home, 'tricky.pdf'
      piped = runScript 'typst.coffee', ['-', '-o', tricky], { input: golden 'tricky.view.json' }
      assert.deepEqual piped, printed "#{tricky}\n"
      assert.ok isPdf tricky

  # ── Mermaid and CodeTour are plain text ─────────────────────────────────

  'A node per step and a box per file': ->
    start = '''
      %% Waystation flow: Server boot path
      flowchart TD
        subgraph f1["src/server.ts"]
          s1["1 · Boot<br/>L5"]
        end
        subgraph f2["src/q.sql"]
          s2["2 · Query<br/>L1-2"]
        end
        s3(["3 · Wrap up"])
        s1 --> s2
        s2 --> s3
    '''
    # A `click` line for each step that has a GitHub address: none for "Wrap up".
    clicks = [
      "  click s1 href \"https://github.com/acme/demo/blob/#{SHA}/src/server.ts#L5\" _blank"
      "  click s2 href \"https://github.com/acme/demo/blob/#{SHA}/src/q.sql#L1-L2\" _blank"
    ]
    assert.equal mermaid.renderMermaid(BOOT_VIEW), [start, clicks..., ''].join '\n'

    # The same on the nine-step fixture: six files, and a note at the end.
    diagram = mermaid.renderMermaid FIXTURE_VIEW
    assert.equal countOf(diagram, ' --> '), STEPS - 1
    assert.equal countOf(diagram, 'subgraph '), 6
    assert.equal countOf(diagram, 'click s'), STEPS - 1
    for n in [1..STEPS]
      assert.match diagram, new RegExp("^\\s+s#{n}[\\[(]", 'm'), "node #{n}"
    # The note-only step is a rounded node, outside the boxes.
    assert.match diagram, new RegExp "^  s#{STEPS}\\(\\[", 'm'

  'Quotes cannot close a label': ->
    title = 'say #quot;hi#quot; #lt;b#gt; #35; #amp; `x`'
    assert.equal mermaid.escapeLabel('say "hi" <b> # & `x`'), title
    lines = mermaid.renderMermaid(way.toFlowView HOSTILE).split '\n'
    node = lines.find (line) -> line.trim().startsWith 's1['
    # The two quotes left are the pair round the label; the rest became entity codes.
    assert.equal countOf(node, '"'), 2
    assert.ok node.includes title

  'A tour step per waypoint': ->
    tour = JSON.parse codetour.renderCodeTour BOOT_VIEW
    assert.deepEqual Object.keys(tour), ['$schema', 'title', 'description', 'ref', 'steps']
    assert.deepEqual [tour.title, tour.steps.length], ['Server boot path', 3]
    # `ref` pins the tour to the commit its line numbers were captured at.
    assert.equal tour.ref, SHA
    [boot, query, wrapUp] = tour.steps
    assert.deepEqual boot,
      { title: 'Boot', description: 'The server starts **here**.', file: 'src/server.ts', line: 5 }
    # A range is selected whole, and its comment hangs under its last line.
    assert.deepEqual [query.file, query.line], ['src/q.sql', 2]
    assert.deepEqual query.selection,
      { start: { line: 1, character: 1 }, end: { line: 2, character: 'FROM flows;'.length + 1 } }
    assert.deepEqual wrapUp, { title: 'Wrap up', description: 'That is the whole route.' }

    # The same on the nine-step fixture: step 1 is a range, step 2 one line.
    built = codetour.buildCodeTour FIXTURE_VIEW
    assert.equal built.steps.length, STEPS
    assert.equal built.ref, FIXTURE.flow.git_commit_sha
    assert.deepEqual built.steps[0].selection.start, { line: 116, character: 1 }
    assert.deepEqual [built.steps[0].file, built.steps[0].line], ['src/cli.ts', 124]
    assert.deepEqual [built.steps[1].line, built.steps[1].selection], [39, undefined]
    assert.deepEqual Object.keys(built.steps[STEPS - 1]), ['title', 'description']
    assert.equal codetour.buildCodeTour(FIXTURE_VIEW, { pinRef: no }).ref, undefined

# The map checks above must be able to fail.
describe 'The map checks', ->
  it 'see an overlap and an arrow through a card', ->
    card = { x0: 10, y0: 10, x1: 110, y1: 60 }
    assert.ok overlaps card, { x0: 100, y0: 50, x1: 200, y1: 120 }
    # Side by side.
    assert.ok not overlaps card, { x0: 110, y0: 10, x1: 210, y1: 60 }
    # Straight through the middle, across and down.
    assert.ok cutsThrough [0, 30], [200, 30], card
    assert.ok cutsThrough [50, 0], [50, 100], card
    # Stops at the left edge; passes underneath.
    assert.ok not cutsThrough [0, 30], [10, 30], card
    assert.ok not cutsThrough [0, 70], [200, 70], card

# ── 2. The recorded output ───────────────────────────────────────────────
#
# tests/golden/render/ holds what the TypeScript renderers printed, for five
# flows: `fixture`, `tricky` (every stored shape, every note construct, the
# slide-fitting cases), `hostile`, `empty` and `one-step`. For each there is
# the aggregate fed in, the view built from it, and every format, plain and
# with options. The CoffeeScript must make the same bytes.

INPUTS = ['fixture', 'tricky', 'hostile', 'empty', 'one-step']

# Each recorded file, by the end of its name, and how to make it from a view.
RECORDED =
  'html': (view) -> html.renderHtml view
  'letter-plain.html': (view) -> html.renderHtml view, { paper: 'Letter', highlight: no }
  'marp.md': (view) -> marp.renderMarp view
  'gaia-6.marp.md': (view) -> marp.renderMarp view, { maxLines: 6, theme: 'gaia' }
  'mmd': (view) -> mermaid.renderMermaid view
  'lr-fenced.mmd': (view) -> mermaid.renderMermaid view, { direction: 'LR', links: no, fenced: yes }
  'tour': (view) -> codetour.renderCodeTour view
  'noref.tour': (view) -> codetour.renderCodeTour view, { pinRef: no }
  'typst.json': (view) -> render.renderTypstData view

# The same options as flags, for the scripts that take them.
FLAGGED = [
  ['html.coffee', [], 'html']
  ['html.coffee', ['--paper', 'Letter', '--no-highlight'], 'letter-plain.html']
  ['marp.coffee', [], 'marp.md']
  ['marp.coffee', ['--max-lines', '6', '--theme', 'gaia'], 'gaia-6.marp.md']
  ['mermaid.coffee', [], 'mmd']
  ['mermaid.coffee', ['--direction', 'LR', '--no-links', '--fenced'], 'lr-fenced.mmd']
  ['codetour.coffee', [], 'tour']
  ['codetour.coffee', ['--no-ref'], 'noref.tour']
]

describe 'The recorded TypeScript output', ->
  for input in INPUTS
    do (input) ->
      it "#{input}: toFlowView builds the recorded view", ->
        aggregate = JSON.parse golden "#{input}.aggregate.json"
        assert.equal JSON.stringify(way.toFlowView(aggregate), null, 2) + '\n', golden "#{input}.view.json"
      for suffix, make of RECORDED
        do (suffix, make) ->
          it "#{input}.#{suffix}", ->
            # A script reads the view as JSON text, so start from the text.
            assert.equal make(JSON.parse golden "#{input}.view.json"), golden "#{input}.#{suffix}"
  for [script, flags, suffix] in FLAGGED
    do (script, flags, suffix) ->
      it "#{[script, flags...].join ' '} prints fixture.#{suffix}", ->
        result = runScript script, ['-', flags...], { input: golden 'fixture.view.json' }
        assert.deepEqual result, printed golden "fixture.#{suffix}"
  return

# ── 3. The wrapper ───────────────────────────────────────────────────────

# Stand-ins for the tools `render.coffee all` builds with. Each adds a line
# to <dir>/calls: its name, then its arguments. The browser's also writes
# the PDF it is asked for, as the real one would. Returns the browser's path.
toolStandIns = (dir, names) ->
  for name in names
    standIn dir, name, "echo \"#{name} $*\" >> '#{dir}/calls'"
  standIn dir, 'chrome', """
    for arg in "$@"; do
      case "$arg" in --print-to-pdf=*) printf 'a stand-in PDF' > "${arg#--print-to-pdf=}" ;; esac
    done
    echo "chrome $*" >> '#{dir}/calls'
  """

# The names `all` gives its files come from the flow's name.
SLUG = 'how-way-export-renders-a-flow'

describe 'render.coffee', ->
  it 'prints one format, from a pipe', ->
    recorded = { html: 'html', mermaid: 'mmd', marp: 'marp.md', codetour: 'tour', typst: 'typst.json' }
    assert.deepEqual Object.keys(render.RENDERERS), Object.keys(recorded)
    # With no flow named the view is read from stdin…
    for format, suffix of recorded
      result = runScript 'render.coffee', [format], { input: golden 'fixture.view.json' }
      assert.deepEqual result, printed(golden "fixture.#{suffix}"), format
    # …and with `-` in its place, as the other scripts have it.
    dashed = runScript 'render.coffee', ['html', '-'], { input: golden 'fixture.view.json' }
    assert.equal dashed.stdout, golden 'fixture.html'

  it 'fetches a flow by id or name, and writes to a file with -o', ->
    withTempDir (dir) ->
      stand = fakeWay dir, golden 'fixture.view.json'
      args = ['mermaid', 'export flow', '--db', '/work/alt/way.db', '-o', 'route.mmd']
      saved = runScript 'render.coffee', args, { cwd: dir, env: { WAY_BIN: stand } }
      assert.deepEqual saved, printed ''
      assert.equal textOf(dir, 'args'), 'export\nexport flow\n--json\n--db\n/work/alt/way.db\n'
      assert.equal textOf(dir, 'route.mmd'), golden 'fixture.mmd'

  it 'shows its usage, and fails on a call it cannot read', ->
    help = runScript 'render.coffee', ['--help']
    assert.deepEqual [help.code, help.stderr], [0, '']
    assert.match help.stdout, /^render\.coffee — .*\n\nUSAGE\n/
    # No format: the usage all the same, on stdout, and the run fails. `way` does this too.
    assert.deepEqual runScript('render.coffee', []), { code: 1, stdout: help.stdout, stderr: '' }
    failures =
      'unknown format "pdf"': ['pdf', '-']
      # A name on every object is not a format.
      'unknown format "toString"': ['toString', '-']
      'expected a <format> and at most one <flowId>': ['html', 'Server', 'boot']
      "Unknown option '--frob'": ['html', '-', '--frob']
    for message, args of failures
      refused = runScript 'render.coffee', args
      assert.deepEqual [refused.code, refused.stdout], [1, ''], message
      assert.ok refused.stderr.startsWith("render.coffee: #{message}"), refused.stderr
      assert.ok refused.stderr.endsWith("\n\n#{help.stdout}"), message
    mixed = runScript 'render.coffee', ['all', '-', '-o', 'x']
    assert.deepEqual mixed, failed 'render.coffee: --out is for one format; `all` takes --out-dir\n'

  it 'all: writes every format, then builds with the tools it finds', ->
    withTempDir (dir) ->
      chrome = toolStandIns dir, ['typst', 'mmdc', 'marp']
      out = path.join dir, 'out'
      result = runScript 'render.coffee', ['all', '--out-dir', out],
        input: golden 'fixture.view.json'
        env: { PATH: [dir, '/usr/bin', '/bin'].join(path.delimiter), CHROME_PATH: chrome }
      said = [
        "wrote #{out}/#{SLUG}.html"
        "built #{out}/#{SLUG}.pdf (from the HTML)"
        "wrote #{out}/#{SLUG}.mmd"
        "wrote #{out}/#{SLUG}.marp.md"
        "wrote #{out}/#{SLUG}.tour"
        "wrote #{out}/typst/flow.json"
        "built #{out}/#{SLUG}.typst.pdf"
        "built #{out}/typst/cards/card-N.png"
        "built #{out}/typst/cards/card-N.svg"
        "built #{out}/#{SLUG}.map.svg"
        "built #{out}/#{SLUG}.map.png"
        "built #{out}/#{SLUG}.map-overview.svg"
        "built #{out}/#{SLUG}.mmd.svg"
        "built #{out}/#{SLUG}.slides.html"
      ]
      assert.deepEqual result, printed ("  #{line}\n" for line in said).join ''

      # The text formats are the recorded ones, under names made from the flow's name.
      written = { 'html': 'html', 'mmd': 'mmd', 'marp.md': 'marp.md', 'tour': 'tour' }
      for ending, suffix of written
        assert.equal textOf(out, "#{SLUG}.#{ending}"), golden("fixture.#{suffix}"), ending
      # The `typst` folder compiles on its own: the data, and a copy of every template.
      assert.equal textOf(out, 'typst', 'flow.json'), golden 'fixture.typst.json'
      templates = (name for name in fs.readdirSync(TEMPLATE_DIR) when name.endsWith '.typ')
      inFolder = fs.readdirSync(path.join out, 'typst').sort()
      assert.deepEqual inFolder, ['cards', 'flow.json', templates...].sort()
      assert.equal textOf(out, 'typst', name), textOf(TEMPLATE_DIR, name), name for name in templates

      # What each tool was asked to do. The browser comes first: it prints the HTML page.
      [browser, tools...] = textOf(dir, 'calls').trimEnd().split '\n'
      assert.equal textOf(out, "#{SLUG}.pdf"), 'a stand-in PDF'
      page = url.pathToFileURL(path.join out, "#{SLUG}.html").href
      assert.match browser, /^chrome --headless=new --user-data-dir=\S+ --no-pdf-header-footer /
      assert.ok browser.endsWith " --generate-pdf-document-outline --print-to-pdf=#{out}/#{SLUG}.pdf #{page}"
      assert.deepEqual tools, [
        "typst compile --input flow=flow.json flow.typ ../#{SLUG}.typst.pdf"
        'typst compile --input flow=flow.json --ppi 144 cards.typ cards/card-{0p}.png'
        'typst compile --input flow=flow.json cards.typ cards/card-{0p}.svg'
        "typst compile --input flow=flow.json map.typ ../#{SLUG}.map.svg"
        "typst compile --input flow=flow.json --ppi 144 map.typ ../#{SLUG}.map.png"
        "typst compile --input flow=flow.json --input detail=titles map.typ ../#{SLUG}.map-overview.svg"
        "mmdc -i #{SLUG}.mmd -o #{SLUG}.mmd.svg -b transparent"
        "marp #{SLUG}.marp.md -o #{SLUG}.slides.html"
      ]

  it 'all: a tool that is not installed is skipped, and the rest goes on', ->
    withTempDir (dir) ->
      # Only the browser's stand-in is there: no typst, no mmdc, no marp.
      chrome = toolStandIns dir, []
      out = path.join dir, 'out'
      result = runScript 'render.coffee', ['all', '-', '--out-dir', out],
        input: golden 'fixture.view.json'
        env: { PATH: dir, CHROME_PATH: chrome }
      assert.equal result.code, 0
      skipped = ['typst', 'typst', 'typst', 'typst', 'typst', 'typst', 'mmdc', 'marp']
      assert.equal result.stderr, ("  skip  #{tool}: not on PATH\n" for tool in skipped).join ''
      assert.equal countOf(result.stdout, '  wrote '), 5
      assert.equal countOf(result.stdout, '  built '), 1
      assert.equal textOf(out, "#{SLUG}.tour"), golden 'fixture.tour'

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# fs = require 'node:fs'
# way = require './src/big'
# html = require './scripts/render/coffee/html'
# golden = (name) -> fs.readFileSync "tests/golden/render/#{name}", 'utf8'
#
# # 1. A view from an aggregate, as `way export --json` builds it
# view = way.toFlowView JSON.parse golden 'tricky.aggregate.json'
# [view.name, view.steps.length]
#
# # 2. One recorded file, checked by hand
# html.renderHtml(JSON.parse golden 'tricky.view.json') is golden 'tricky.html'   # → true
#
# # 3. After changing a renderer's output on purpose: rewrite the file it touches
# view = JSON.parse golden 'tricky.view.json'
# fs.writeFileSync 'tests/golden/render/tricky.html', html.renderHtml view
#
# From a shell, one scenario by name:
#   node --require coffeescript/register --test \
#     --test-name-pattern='^Render a flow to other formats Hostile text is escaped$' tests/render.test.coffee
