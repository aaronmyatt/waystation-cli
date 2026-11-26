# ──────────────────────────────────────────────────────────────────────────
# The finder: from a story's name to its code.
#
#   npm run entry -- "Capture a range"          the section and its functions
#   npm run entry -- "range"                    part of a name is enough
#   npm run entry -- "Show a flow > No flow matches"   say which, when two
#                                                      stories share a name
#   npm run entry -- --debug "Capture a range"  a debugger command for it
#   npm run entry -- --debug --run "Capture a range"   …and start it
#
# It takes a Feature, Rule or Scenario name and prints where that section of
# src/big.coffee is, as `file:first-last`, then each function in it with its
# line. Line numbers are worked out here, on every run. They are never
# written into a feature file.
#
# People and agents run the same script, so an agent reads one slice of the
# big file, not all of it.
#
# References:
#   • util.parseArgs:        https://nodejs.org/api/util.html#utilparseargsconfig
#   • node inspect:          https://nodejs.org/api/debugger.html
#   • probe mode:            run `node inspect --help`
#   • CoffeeScript compile:  https://coffeescript.org/#nodejs-usage
#   • child_process.spawn:   https://nodejs.org/api/child_process.html#child_processspawncommand-args-options
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
{ spawn } = require 'node:child_process'
{ parseArgs } = require 'node:util'
CoffeeScript = require 'coffeescript'
features = require '../tests/support/features'

USAGE = '''
  entry.coffee [--debug [--run]] <Feature, Rule or Scenario name>

    <name>     word for word, or any part of it, in any case.
               "Feature > Scenario" picks one when two stories share a name.
    --debug    print a debugger command for a scenario: its test, with a
               breakpoint on each function in its section.
    --run      with --debug: start that debugger.
'''

# The scenario tests for the big file's own sections.
TEST_FILE = 'tests/big.test.coffee'

# ── Find ─────────────────────────────────────────────────────────────────

lower = (text) -> text.toLowerCase()

# `Show a flow > No flow matches` → `show a flow > no flow matches`.
normalise = (query) -> (part.trim() for part in lower(query).split '>').join ' > '

# "Feature > Rule > Scenario" for one candidate.
pathOf = (candidate) ->
  parts = [candidate.feature, candidate.rule, candidate.name]
  (part for part, index in parts when part and parts.indexOf(part) is index).join ' > '

# Everything a name can land on: each heading in the big file, plus each
# scenario that has no comment of its own. Such a scenario lands on its
# Rule's section, or on its Feature's when it is outside any Rule.
listCandidates = (sections, stories) ->
  candidates = ({ section..., section } for section in sections)
  under = (story, kind, name) ->
    sections.find (section) ->
      section.feature is story.name and section.kind is kind and section.name is name
  for story in stories
    for scenario in story.scenarios
      continue if under story, 'Scenario', scenario.name
      home = (scenario.rule and under story, 'Rule', scenario.rule) or
        under story, 'Feature', story.name
      candidates.push
        kind: 'Scenario'
        name: scenario.name
        feature: story.name
        rule: scenario.rule
        section: home ? null
        borrowed: home?
  candidates

# A name matches word for word first, then as part of a heading. Case never
# matters. Returns { exact, matches }.
find = (query, candidates) ->
  wanted = normalise query
  exact = candidates.filter (candidate) ->
    full = lower pathOf candidate
    lower(candidate.name) is wanted or full is wanted or full.endsWith " > #{wanted}"
  return { exact: yes, matches: exact } if exact.length
  field = if '>' in query then pathOf else (candidate) -> candidate.name
  { exact: no, matches: candidates.filter (candidate) -> lower(field candidate).includes wanted }

# ── Describe ─────────────────────────────────────────────────────────────

# The comment lines that open a section, after its heading. In a pointer
# section these say where the code is.
openingComment = (lines, section) ->
  comment = []
  for line in lines[section.start...section.end]
    break unless /^\s*#/.test line
    comment.push line
  comment

# The lines the finder prints for one match.
describeMatch = (candidate, lines, bigName) ->
  { section } = candidate
  out = ["#{bigName}:#{section.start}-#{section.end}  #{section.kind}: #{section.name}"]
  if candidate.borrowed
    out.push "  \"#{candidate.name}\" has no comment of its own; this is the section it is in."
  if section.functions.length
    width = Math.max (fn.name.length for fn in section.functions)...
    out.push "  #{fn.name.padEnd width}  #{bigName}:#{fn.line}" for fn in section.functions
  else
    out.push '  No functions here. The section says where its code is:'
    out.push "  #{line}" for line in openingComment lines, section
  out

# ── Debug ────────────────────────────────────────────────────────────────

# For each function, the line of compiled JavaScript to stop on.
#
# `coffeescript/register` compiles the big file in memory, so the debugger
# sees JavaScript line numbers under the `.coffee` file name. The source map
# turns a function's source line into the first JavaScript line inside its
# body. V8 then slides the breakpoint to the next statement it can stop on.
#
# `sourceMap.lines[g].columns[n].sourceLine` is the 0-based source line that
# 0-based JavaScript line `g` came from.
# Ref: https://coffeescript.org/#source-maps
breakpoints = (bigText, wanted) ->
  mapped = CoffeeScript.compile(bigText, { sourceMap: yes }).sourceMap.lines
  sourceLines = (index) -> (column.sourceLine for column in mapped[index]?.columns ? [] when column)
  all = features.readFunctions bigText
  total = bigText.split('\n').length
  for fn in wanted
    following = all.find (other) -> other.line > fn.line
    bodyEnd = if following then following.line - 1 else total
    definition = mapped.findIndex (_, index) -> (fn.line - 1) in sourceLines index
    inBody = (index) -> sourceLines(index).some (line) -> fn.line - 1 < line <= bodyEnd - 1
    body = definition + 1
    body += 1 while body < mapped.length and not inBody body
    { fn..., jsLine: if definition >= 0 and body < mapped.length then body + 1 else null }

# `--test-name-pattern` takes a regular expression, and a scenario's name can
# hold characters that mean something in one.
# Ref: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide/Regular_expressions#escaping
escapeRegExp = (text) -> text.replace /[.*+?^${}()|[\]\\]/g, '\\$&'

# Quote one word for a POSIX shell.
shellQuote = (word) ->
  if /^[\w@%+=:,.\/-]+$/.test word then word else "'#{word.replace /'/g, "'\\''"}'"

# What `--debug` prints, and what `--run` starts.
#
# The test file is run as a plain script, not through `node --test`. That
# keeps the tests in the process being debugged; `--test` would start a
# child for them.
debugPlan = (candidate, bigText, bigName) ->
  stops = breakpoints(bigText, candidate.section.functions).filter (stop) -> stop.jsLine
  pattern = "^#{escapeRegExp candidate.feature} #{escapeRegExp candidate.name}$"
  nodeArgs = ['--require', 'coffeescript/register', "--test-name-pattern=#{pattern}", TEST_FILE]
  short = path.basename bigName
  commands = ("sb('#{short}', #{stop.jsLine})" for stop in stops)
  probes = []
  probes.push '--probe', "#{short}:#{stop.jsLine}", '--expr', 'arguments.length' for stop in stops
  { stops, commands, launch: ['inspect', '--port=0', nodeArgs...], probe: ['inspect', probes..., '--', nodeArgs...] }

describeDebug = (plan, bigName) ->
  out = ['', 'Start the debugger on this scenario\'s test:']
  out.push "  node #{plan.launch.map(shellQuote).join ' '}"
  out.push '', 'At the first `debug>` prompt, set a breakpoint in each function, then `c`:'
  for stop, index in plan.stops
    out.push "  #{plan.commands[index].padEnd 28}  # #{stop.name}, #{bigName}:#{stop.line}"
  out.push '  c'
  out.push '', 'Or, with no prompt to drive, print a value each time a function is reached:'
  out.push "  node #{plan.probe.map(shellQuote).join ' '}"
  out.push '', 'The debugger lists compiled JavaScript, so its line numbers are the'
  out.push 'ones above, not the ones in the source file.'
  out

# Start `node inspect`, send the breakpoints and `c` one at a time, then
# hand the keyboard over.
#
# The commands are not simply piped in, for two reasons seen in practice:
# anything written before the debugger is ready is lost, and a prompt is
# shown as soon as it connects, a moment before the program has stopped on
# its first line. So nothing is sent until "Break on start" has been
# printed, and each command waits for the prompt after the one before it.
runDebugger = (plan, cwd) ->
  child = spawn process.execPath, plan.launch, { cwd, stdio: ['pipe', 'pipe', 'inherit'] }
  queue = [plan.commands..., 'c']
  seen = ''
  stopped = no
  child.stdout.on 'data', (chunk) ->
    process.stdout.write chunk
    return unless queue?
    seen += chunk
    stopped or= /Break on start/.test seen
    return unless stopped and seen.endsWith 'debug> '
    seen = ''
    if queue.length
      child.stdin.write "#{queue.shift()}\n"
    else
      queue = null
      process.stdin.pipe child.stdin
  child.on 'exit', (code) ->
    process.stdin.unpipe child.stdin
    process.stdin.pause()
    process.exitCode = code ? 1

# ── Command line ─────────────────────────────────────────────────────────

# Look a name up. Returns { code, out, err, plan }: what to print and the
# exit status. `plan` is set when a debugger command was worked out.
lookup = ({ query, debug = no, bigText, stories, bigName = 'src/big.coffee' }) ->
  lines = bigText.split '\n'
  sections = features.readSections bigText
  { exact, matches } = find query, listCandidates sections, stories
  placed = matches.filter (candidate) -> candidate.section
  unless placed.length
    return { code: 1, out: [], err: ["Nothing in #{bigName} is named \"#{query}\". Is its story in yet?"] }
  unless exact or placed.length is 1
    err = ["Several headings contain \"#{query}\". Name one:"]
    err.push "  #{candidate.kind}: #{pathOf candidate}" for candidate in placed
    return { code: 1, out: [], err }
  out = []
  out.push describeMatch(candidate, lines, bigName)... for candidate in placed
  return { code: 0, out, err: [] } unless debug
  scenarios = placed.filter (candidate) -> candidate.kind is 'Scenario'
  unless scenarios.length
    return { code: 1, out, err: ['--debug takes a scenario\'s name, to know which test to run.'] }
  if scenarios.length > 1
    err = ["Several scenarios are named \"#{query}\". Say which:"]
    err.push "  #{pathOf candidate}" for candidate in scenarios
    return { code: 1, out, err }
  [scenario] = scenarios
  unless scenario.section.functions.length
    return { code: 1, out, err: ["The section for \"#{scenario.name}\" has no functions to stop in."] }
  plan = debugPlan scenario, bigText, bigName
  { code: 0, out: [out..., describeDebug(plan, bigName)...], err: [], plan }

main = ->
  try
    { values, positionals } = parseArgs
      args: process.argv[2..]
      options:
        debug: { type: 'boolean' }
        run: { type: 'boolean' }
        help: { type: 'boolean', short: 'h' }
      allowPositionals: yes
  catch err
    console.error "#{err.message}\n\n#{USAGE}"
    process.exitCode = 1
    return
  if values.help or not positionals.length
    console.log USAGE
    process.exitCode = if values.help then 0 else 1
    return
  result = lookup
    query: positionals.join ' '
    debug: values.debug or values.run
    bigText: fs.readFileSync features.BIG_FILE, 'utf8'
    stories: features.loadFeatures()
    bigName: path.relative features.ROOT, features.BIG_FILE
  console.log result.out.join '\n' if result.out.length
  console.error result.err.join '\n' if result.err.length
  process.exitCode = result.code
  runDebugger result.plan, features.ROOT if values.run and result.plan
  return

main() if require.main is module

module.exports = { find, listCandidates, lookup, breakpoints, debugPlan, pathOf, normalise }

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# entry = require './scripts/entry'
# big = '''
#   # Feature: Apply a discount code
#   # Scenario: Apply a valid code
#   applyCode = (cart, code) ->
#     cart.total - code.off
#   module.exports = { applyCode }
# '''
# stories = [{ name: 'Apply a discount code', rules: [], scenarios: [
#   { name: 'Apply a valid code', tags: [], rule: null }
#   { name: 'Reject an expired code', tags: [], rule: null } ] }]
# entry.lookup({ query: 'valid', bigText: big, stories }).out
# # → [ 'src/big.coffee:2-4  Scenario: Apply a valid code', '  applyCode  src/big.coffee:3' ]
# entry.lookup({ query: 'Refund a code', bigText: big, stories }).err
# # → [ 'Nothing in src/big.coffee is named "Refund a code". Is its story in yet?' ]
