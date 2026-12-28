# spec-to-code-map

> Auto-created flow for match

## [Start: a scenario](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/capabilities/add-a-waypoint/add-a-waypoint.feature#L34)

The spec holds names and nothing else: no file, no line, no tag that points at code. Everything below starts from this name.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/capabilities/add-a-waypoint/add-a-waypoint.feature#L34)
```text
   34:     Scenario: Capture a range
   35:       Given a file "src/server.ts" of 10 lines
   36:       When a developer runs "way add src/server.ts:2:5"
   37:       Then the stored context_lines are lines 2 to 5 and nothing more
   38:       And context_start_line is 2 and matched_index_in_context is 0
   39:       And line_no is 2
   40:       And the stored line is all four lines, joined by newlines
```


## [Its name in the code](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L115)

The comment is the whole link. Search the big file for the name and you land here. Scenario comments may be stacked above one function when they share it.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L115)
```text
   115: # Scenario: Capture a range
   116: # Scenario: A line past the end of the file
   117: # Scenario: A range past the end of the file
   118: # Build the row for `matches`. `grep_meta` is what `way show` and
   119: # `way export` draw the code from; without it a step is a heading with
   120: # nothing under it.
   121: #
   122: # A file that ends with a line break has one more, empty, line after it,
   123: # and that line counts.
   124: buildMatchFromCapture = (filePath, fileText, lineNo, endLine) ->
```


## [What counts as a heading](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L82)

One pattern for headings and one for functions. The finder and the sync check both read the file through these, so they can never disagree about what a section is.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L82)
```text
   82: HEADING = /^\s*#\s*(Feature|Rule|Scenario):\s*(.+?)\s*$/
   83: # A top-level function: `name = (args) ->`, `name = ->`, either arrow.
   84: FUNCTION = /^([A-Za-z_$][\w$]*)\s*=\s*(\(.*\)\s*)?[-=]>/
   85: BLANK_OR_COMMENT = /^\s*(#.*)?$/
```


## [Headings become sections](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L129)

Where a section ends is a rule, not a stored number. A Rule or Feature always closes what is above it; stacked Scenario comments share the code below them.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L129)
```text
   129: readSections = (text) ->
   130:   lines = text.split '\n'
   131:   headings = readHeadings text
   132:   functions = readFunctions text
   133:   last = endOfStories lines
   134:   hasCodeBetween = (from, to) ->
   135:     for index in [from...to - 1] by 1
   136:       return yes unless BLANK_OR_COMMENT.test lines[index]
   137:     no
   138:   feature = null
   139:   rule = null
   140:   sections = []
   141:   for heading, position in headings
   142:     if heading.kind is 'Feature'
   143:       feature = heading.name
   144:       rule = null
   145:     rule = heading.name if heading.kind is 'Rule'
   146:     end = last
   147:     for next in headings[position + 1..]
   148:       continue unless next.kind in CLOSES[heading.kind]
   149:       continue if next.kind is 'Scenario' and not hasCodeBetween heading.line, next.line
   150:       end = next.line - 1
   151:       break
   152:     end -= 1 while end > heading.line and /^\s*$/.test lines[end - 1]
   153:     end = Math.max end, heading.line
   154:     sections.push {
   155:       heading...
   156:       feature
   157:       rule: if heading.kind is 'Feature' then null else rule
   158:       start: heading.line
   159:       end
   160:       functions: (fn for fn in functions when heading.line < fn.line <= end)
   161:     }
   162:   sections
```


## [A scenario with no comment](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L62)

Scenario comments are optional. A scenario that has none still lands somewhere: on its Rule's section, or its Feature's.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L62)
```text
   62: listCandidates = (sections, stories) ->
   63:   candidates = ({ section..., section } for section in sections)
   64:   under = (story, kind, name) ->
   65:     sections.find (section) ->
   66:       section.feature is story.name and section.kind is kind and section.name is name
   67:   for story in stories
   68:     for scenario in story.scenarios
   69:       continue if under story, 'Scenario', scenario.name
   70:       home = (scenario.rule and under story, 'Rule', scenario.rule) or
   71:         under story, 'Feature', story.name
   72:       candidates.push
   73:         kind: 'Scenario'
   74:         name: scenario.name
   75:         feature: story.name
   76:         rule: scenario.rule
   77:         section: home ? null
   78:         borrowed: home?
   79:   candidates
```


## [Exact name, then part](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L83)

A name matches word for word first, so a short heading is not drowned by longer ones that contain it. `Feature > Scenario` picks one when two stories share a name.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L83)
```text
   83: find = (query, candidates) ->
   84:   wanted = normalise query
   85:   exact = candidates.filter (candidate) ->
   86:     full = lower pathOf candidate
   87:     lower(candidate.name) is wanted or full is wanted or full.endsWith " > #{wanted}"
   88:   return { exact: yes, matches: exact } if exact.length
   89:   field = if '>' in query then pathOf else (candidate) -> candidate.name
   90:   { exact: no, matches: candidates.filter (candidate) -> lower(field candidate).includes wanted }
```


## [Source line to JavaScript line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L129)

`coffeescript/register` compiles in memory, so the debugger sees JavaScript line numbers under the `.coffee` name. The source map turns a function's line into the first line inside its body.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L129)
```text
   129: breakpoints = (bigText, wanted) ->
   130:   mapped = CoffeeScript.compile(bigText, { sourceMap: yes }).sourceMap.lines
   131:   sourceLines = (index) -> (column.sourceLine for column in mapped[index]?.columns ? [] when column)
   132:   all = features.readFunctions bigText
   133:   total = bigText.split('\n').length
   134:   for fn in wanted
   135:     following = all.find (other) -> other.line > fn.line
   136:     bodyEnd = if following then following.line - 1 else total
   137:     definition = mapped.findIndex (_, index) -> (fn.line - 1) in sourceLines index
   138:     inBody = (index) -> sourceLines(index).some (line) -> fn.line - 1 < line <= bodyEnd - 1
   139:     body = definition + 1
   140:     body += 1 while body < mapped.length and not inBody body
   141:     { fn..., jsLine: if definition >= 0 and body < mapped.length then body + 1 else null }
```


## [A debugger command per scenario](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L157)

The scenario's name picks the test (`--test-name-pattern`), and its section's functions pick the breakpoints. The test file runs as a plain script so the tests stay in the debugged process.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/entry.coffee#L157)
```text
   157: debugPlan = (candidate, bigText, bigName) ->
   158:   stops = breakpoints(bigText, candidate.section.functions).filter (stop) -> stop.jsLine
   159:   pattern = "^#{escapeRegExp candidate.feature} #{escapeRegExp candidate.name}$"
   160:   nodeArgs = ['--require', 'coffeescript/register', "--test-name-pattern=#{pattern}", TEST_FILE]
   161:   short = path.basename bigName
   162:   commands = ("sb('#{short}', #{stop.jsLine})" for stop in stops)
   163:   probes = []
   164:   probes.push '--probe', "#{short}:#{stop.jsLine}", '--expr', 'arguments.length' for stop in stops
   165:   { stops, commands, launch: ['inspect', '--port=0', nodeArgs...], probe: ['inspect', probes..., '--', nodeArgs...] }
```


## [The sync check](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L175)

A plain test. It fails when a heading names nothing real, when a story has no section, or when sections leave folder order. It runs on every save with `npm run check:watch`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L175)
```text
   175: checkSync = ({ features, bigText, adjacent = [], movingIn = no, bigName = 'src/big.coffee' }) ->
   176:   errors = []
   177:   byName = {}
   178:   byName[feature.name] = feature for feature in features
   179:   order = (feature.name for feature in features)
   180:   headings = readHeadings bigText
   181:   seen = []
   182:   current = null
   183:   rulesSeen = []
   184: 
   185:   # A section must list every Rule of its Feature, in order.
   186:   closeSection = (line) ->
   187:     return unless current
   188:     wanted = (rule.name for rule in current.rules)
   189:     return if wanted.join('\n') is rulesSeen.join('\n')
   190:     errors.push "#{bigName}:#{line}: the section for \"Feature: #{current.name}\" " +
   191:       "must have these Rules, in this order: #{wanted.join(' | ') or '(none)'}"
   192: 
   193:   sectionLine = 0
   194:   for heading in headings
   195:     where = "#{bigName}:#{heading.line}"
   196:     switch heading.kind
   197:       when 'Feature'
   198:         closeSection sectionLine
   199:         sectionLine = heading.line
   200:         rulesSeen = []
   201:         current = byName[heading.name] ? null
   202:         unless current
   203:           errors.push "#{where}: no capability has \"Feature: #{heading.name}\""
   204:           continue
```


## [Tests named after scenarios](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L259)

Each scenario runs as a test of the same name, so the name finds the test too. A key that names no scenario fails, which stops a test drifting from the spec.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/support/features.coffee#L259)
```text
   259: scenarios = (featureName, tests, options = {}) ->
   260:   movingIn = options.movingIn ? STORIES_STILL_MOVING_IN
   261:   feature = (options.features ? loadFeatures()).find (candidate) -> candidate.name is featureName
   262:   throw new Error "No capability has \"Feature: #{featureName}\"" unless feature
   263:   known = (scenario.name for scenario in feature.scenarios)
   264:   describe feature.name, ->
   265:     for scenario in feature.scenarios
   266:       do (scenario) ->
   267:         test = tests[scenario.name]
   268:         if '@todo' in scenario.tags or (not test and movingIn)
   269:           it.todo scenario.name
   270:         else if test
   271:           it scenario.name, test
   272:         else
   273:           it scenario.name, -> assert.fail "Scenario \"#{scenario.name}\" has no test"
   274:     for name of tests when name not in known
   275:       do (name) ->
   276:         it name, -> assert.fail "\"#{name}\" names no scenario of \"Feature: #{featureName}\""
   277:     return
   278:   return
```


## [The scenario's test](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L181)

Given, When, Then in a few lines: a ten-line file, one `add`, then what was stored. It reaches the big file only through its one export.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L181)
```text
   181:   'Capture a range': ->
   182:     withServerFile ({ db, add }) ->
   183:       add { spec: 'src/server.ts:2:5' }
   184:       match = storedMatch db
   185:       assert.deepEqual match.meta.context_lines, TEN_LINES[1..4]
   186:       assert.deepEqual [match.meta.context_start_line, match.meta.matched_index_in_context], [2, 0]
   187:       assert.equal match.line_no, 2
   188:       assert.equal match.line, TEN_LINES[1..4].join '\n'
```


## [A guard for one big scope](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big_shape.test.coffee#L65)

CoffeeScript has no `var`. A local named like a top-level function overwrites it, silently. This check caught exactly that during the port (`probe`).



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big_shape.test.coffee#L65)
```text
   65: inspect = (text) ->
   66:   program = CoffeeScript.compile(text, { ast: yes }).program
   67:   topLevel = []
   68:   functions = []
   69:   for statement in program.body
   70:     assignment = statement.expression
   71:     continue unless statement.type is 'ExpressionStatement' and assignment?.type is 'AssignmentExpression'
   72:     topLevel.push boundNames(assignment.left)...
   73:     continue unless assignment.left.type is 'Identifier' and assignment.right.type in FUNCTION_TYPES
   74:     functions.push
   75:       name: assignment.left.name
   76:       line: statement.loc.start.line
   77:       endLine: statement.loc.end.line
   78:   clobbers = []
   79:   walk program.body, 0, (node, depth) ->
   80:     return unless depth > 0
   81:     targets = switch node.type
   82:       when 'AssignmentExpression' then boundNames node.left
   83:       when 'For' then [boundNames(node.name)..., boundNames(node.index)...]
   84:       else []
   85:     for name in targets when name in topLevel
   86:       clobbers.push { name, line: node.loc.start.line }
   87:   { topLevel, functions, clobbers }
```

