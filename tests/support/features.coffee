# ──────────────────────────────────────────────────────────────────────────
# Reads the two things the workflow keeps in step:
#
#   • the stories     capabilities/<slug>/<slug>.feature (Gherkin)
#   • the big file    src/big.coffee, whose comments name those stories
#
# Three callers share this file, so they can never disagree about what a
# heading or a section is:
#
#   • tests/big_file.test.coffee   the sync check
#   • scripts/entry.coffee         the finder
#   • tests/*.test.coffee          `scenarios`, which names each test after
#                                  its scenario
#
# References:
#   • Gherkin parser:   https://github.com/cucumber/gherkin#usage
#   • Gherkin syntax:   https://cucumber.io/docs/gherkin/reference/
#   • node:test:        https://nodejs.org/api/test.html
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
assert = require 'node:assert/strict'
{ describe, it } = require 'node:test'
gherkin = require '@cucumber/gherkin'
messages = require '@cucumber/messages'

ROOT = path.resolve __dirname, '..', '..'
CAPABILITIES = path.join ROOT, 'capabilities'
BIG_FILE = path.join ROOT, 'src', 'big.coffee'
HELPERS_FILE = path.join ROOT, 'src', 'big_helpers.coffee'
# Files that sit beside the big file and must hold no story headings.
ADJACENT_FILES = [
  HELPERS_FILE
  path.join ROOT, 'src', 'cli.coffee'
  path.join ROOT, 'src', 'sqlite.coffee'
]

# Every story is in the big file, so a story with no section fails the sync
# check and a scenario with no test fails the run. Set this to `yes` only
# while moving a batch of stories in: then the missing ones are counted and
# shown as todos instead.
STORIES_STILL_MOVING_IN = no

# ── The stories ──────────────────────────────────────────────────────────

# Parse one feature file into the few fields the workflow needs.
# Ref: https://github.com/cucumber/gherkin/blob/main/javascript/README.md
parseFeature = (file) ->
  builder = new gherkin.AstBuilder messages.IdGenerator.uuid()
  parser = new gherkin.Parser builder, new gherkin.GherkinClassicTokenMatcher()
  feature = parser.parse(fs.readFileSync file, 'utf8').feature
  rules = []
  scenarios = []
  addScenario = (node, rule) ->
    scenarios.push
      name: node.name
      tags: (tag.name for tag in node.tags)
      line: node.location.line
      rule: rule
  for child in feature.children
    addScenario child.scenario, null if child.scenario
    continue unless child.rule
    rules.push { name: child.rule.name, line: child.rule.location.line }
    for inner in child.rule.children when inner.scenario
      addScenario inner.scenario, child.rule.name
  { file, name: feature.name, description: feature.description, rules, scenarios }

# Every capability, in folder order. A folder with no feature file named
# after it is not a capability and is left alone.
loadFeatures = (root = CAPABILITIES) ->
  return [] unless fs.existsSync root
  features = []
  for slug in fs.readdirSync(root).sort()
    file = path.join root, slug, "#{slug}.feature"
    continue unless fs.existsSync file
    features.push { slug, parseFeature(file)... }
  features

# ── The big file's headings ──────────────────────────────────────────────

HEADING = /^\s*#\s*(Feature|Rule|Scenario):\s*(.+?)\s*$/
# A top-level function: `name = (args) ->`, `name = ->`, either arrow.
FUNCTION = /^([A-Za-z_$][\w$]*)\s*=\s*(\(.*\)\s*)?[-=]>/
BLANK_OR_COMMENT = /^\s*(#.*)?$/

# Every heading comment in `text`, with its 1-based line.
readHeadings = (text) ->
  headings = []
  for line, index in text.split '\n'
    found = HEADING.exec line
    headings.push { kind: found[1], name: found[2], line: index + 1 } if found
  headings

# Every top-level function in `text`, with its 1-based line.
readFunctions = (text) ->
  functions = []
  for line, index in text.split '\n'
    found = FUNCTION.exec line
    functions.push { name: found[1], line: index + 1 } if found
  functions

# The line the stories stop at: the big file's closing `module.exports`,
# less the comment directly above it and the blank lines above that. A blank
# line must separate that comment from the last section, so a pointer
# section's own comment is never taken for it.
endOfStories = (lines) ->
  end = lines.length
  for line, index in lines when /^module\.exports\b/.test line
    end = index
    break
  end -= 1 while end > 0 and /^\s*#/.test lines[end - 1]
  end -= 1 while end > 0 and /^\s*$/.test lines[end - 1]
  end

# Which kinds of heading close a section of each kind.
CLOSES =
  Feature: ['Feature']
  Rule: ['Feature', 'Rule']
  Scenario: ['Feature', 'Rule', 'Scenario']

# Lay the headings out as sections: each gets a start line, an end line, the
# Feature and Rule it sits under, and the functions inside it.
#
# Scenario comments may be stacked above one piece of code. Stacked
# scenarios share that code, so one Scenario comment only closes another
# once some code has come between the two. A Rule or Feature comment always
# closes what is above it.
readSections = (text) ->
  lines = text.split '\n'
  headings = readHeadings text
  functions = readFunctions text
  last = endOfStories lines
  hasCodeBetween = (from, to) ->
    for index in [from...to - 1] by 1
      return yes unless BLANK_OR_COMMENT.test lines[index]
    no
  feature = null
  rule = null
  sections = []
  for heading, position in headings
    if heading.kind is 'Feature'
      feature = heading.name
      rule = null
    rule = heading.name if heading.kind is 'Rule'
    end = last
    for next in headings[position + 1..]
      continue unless next.kind in CLOSES[heading.kind]
      continue if next.kind is 'Scenario' and not hasCodeBetween heading.line, next.line
      end = next.line - 1
      break
    end -= 1 while end > heading.line and /^\s*$/.test lines[end - 1]
    end = Math.max end, heading.line
    sections.push {
      heading...
      feature
      rule: if heading.kind is 'Feature' then null else rule
      start: heading.line
      end
      functions: (fn for fn in functions when heading.line < fn.line <= end)
    }
  sections

# ── The sync check ───────────────────────────────────────────────────────

# Compare the stories with the big file's headings. Pure: text in, findings
# out, so the same call gives the same answer every time.
#
#   features   from loadFeatures
#   bigText    the big file's text
#   adjacent   [{ file, text }] files that must hold no headings
#   movingIn   count missing stories instead of failing on them
#
# Returns { errors: [string], storiesIn, storiesTotal }.
checkSync = ({ features, bigText, adjacent = [], movingIn = no, bigName = 'src/big.coffee' }) ->
  errors = []
  byName = {}
  byName[feature.name] = feature for feature in features
  order = (feature.name for feature in features)
  headings = readHeadings bigText
  seen = []
  current = null
  rulesSeen = []

  # A section must list every Rule of its Feature, in order.
  closeSection = (line) ->
    return unless current
    wanted = (rule.name for rule in current.rules)
    return if wanted.join('\n') is rulesSeen.join('\n')
    errors.push "#{bigName}:#{line}: the section for \"Feature: #{current.name}\" " +
      "must have these Rules, in this order: #{wanted.join(' | ') or '(none)'}"

  sectionLine = 0
  for heading in headings
    where = "#{bigName}:#{heading.line}"
    switch heading.kind
      when 'Feature'
        closeSection sectionLine
        sectionLine = heading.line
        rulesSeen = []
        current = byName[heading.name] ? null
        unless current
          errors.push "#{where}: no capability has \"Feature: #{heading.name}\""
          continue
        if heading.name in seen
          errors.push "#{where}: \"Feature: #{heading.name}\" already has a section"
          continue
        previous = seen[seen.length - 1]
        if previous? and order.indexOf(previous) > order.indexOf(heading.name)
          errors.push "#{where}: \"Feature: #{heading.name}\" is out of order; " +
            'sections follow the capabilities folders'
        seen.push heading.name
      when 'Rule'
        unless current
          errors.push "#{where}: \"Rule: #{heading.name}\" is outside any Feature's section"
          continue
        rulesSeen.push heading.name
      when 'Scenario'
        unless current
          errors.push "#{where}: \"Scenario: #{heading.name}\" is outside any Feature's section"
          continue
        names = (scenario.name for scenario in current.scenarios)
        unless heading.name in names
          errors.push "#{where}: \"Scenario: #{heading.name}\" isn't in " +
            path.basename current.file
  closeSection sectionLine

  missing = (feature for feature in features when feature.name not in seen)
  unless movingIn
    for feature in missing
      errors.push "#{path.basename feature.file}: \"Feature: #{feature.name}\" " +
        "has no section in #{bigName}"

  for { file, text } in adjacent
    for heading in readHeadings text
      errors.push "#{file}:#{heading.line}: \"#{heading.kind}: #{heading.name}\" " +
        "is a story heading; it belongs in #{bigName}"

  { errors, storiesIn: features.length - missing.length, storiesTotal: features.length }

# Lines that are neither blank nor a comment: a fair measure of code size.
codeLines = (text) ->
  count = 0
  count += 1 for line in text.split '\n' when not BLANK_OR_COMMENT.test line
  count

# ── Scenario tests ───────────────────────────────────────────────────────

# Register one test per scenario of a Feature, named after the scenario, so
# a scenario's name finds its test as well as its code:
#
#   node --test-name-pattern='^Add a waypoint Capture a range$' …
#
# `tests` maps scenario name → test function. A `@todo` scenario is a todo.
# A scenario with no function is a todo while stories are moving in and a
# failure after. A key that names no scenario always fails, so a test's name
# cannot drift from the spec.
# Ref: https://nodejs.org/api/test.html#describename-options-fn
scenarios = (featureName, tests, options = {}) ->
  movingIn = options.movingIn ? STORIES_STILL_MOVING_IN
  feature = (options.features ? loadFeatures()).find (candidate) -> candidate.name is featureName
  throw new Error "No capability has \"Feature: #{featureName}\"" unless feature
  known = (scenario.name for scenario in feature.scenarios)
  describe feature.name, ->
    for scenario in feature.scenarios
      do (scenario) ->
        test = tests[scenario.name]
        if '@todo' in scenario.tags or (not test and movingIn)
          it.todo scenario.name
        else if test
          it scenario.name, test
        else
          it scenario.name, -> assert.fail "Scenario \"#{scenario.name}\" has no test"
    for name of tests when name not in known
      do (name) ->
        it name, -> assert.fail "\"#{name}\" names no scenario of \"Feature: #{featureName}\""
    return
  return

module.exports = {
  ROOT, CAPABILITIES, BIG_FILE, HELPERS_FILE, ADJACENT_FILES, STORIES_STILL_MOVING_IN
  parseFeature, loadFeatures
  readHeadings, readFunctions, readSections, endOfStories
  checkSync, codeLines
  scenarios
}

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# f = require './tests/support/features'
# (feature.name for feature in f.loadFeatures())        # the stories, in order
# fs = require 'node:fs'
# big = fs.readFileSync f.BIG_FILE, 'utf8'
# ("#{s.kind}: #{s.name} #{s.start}-#{s.end}" for s in f.readSections big)
# f.checkSync({ features: f.loadFeatures(), bigText: big, movingIn: yes }).errors   # → []
