# add-waypoint-end-to-end

> Auto-created flow for match

## [From the command line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L138)

The edge only renames things: options become the story's input.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L138)
```text
   138:     when 'add'
   139:       way.addWaypoint {
   140:         spec: rest[0]
   141:         flow: values.flow
   142:         localOnly: values['local-only']
   143:         title: values.title
   144:         desc: values.desc
```


## [The whole story](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L68)

The spec and the file are checked before the database is opened. A mistyped command stores nothing and creates no file.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L68)
```text
   68: addWaypoint = (input, deps) ->
   69:   { filePath, lineNo, endLine } = parseAddSpec input.spec, deps.cwd
   70:   match = buildMatchFromCapture filePath, readSourceFile(filePath), lineNo, endLine
   71:   saved = saveMatch {
   72:     db: openDb deps
   73:     match
   74:     flowId: input.flow
   75:     defaultLocalOnly: input.localOnly
   76:     stepTitle: input.title
   77:     stepDesc: input.desc
   78:   }, deps
   79:   { stdout: "#{savedLine saved, input}\n" }
```


## [Reading path:line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L91)

The split is on the last one or two colons, so a colon inside the path survives. The line must be a number of 1 or more.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L91)
```text
   91: parseAddSpec = (spec, cwd = process.cwd()) ->
   92:   throw new Error 'add: expected <path>:<line>[:<endLine>] argument' unless spec
   93:   parts = spec.split ':'
   94:   throw new Error "add: malformed spec \"#{spec}\" (expected <path>:<line>)" if parts.length < 2
   95:   numbers = if parts.length >= 3 then 2 else 1
   96:   [lineText, endText] = parts.slice -numbers
   97:   filePath = path.resolve cwd, parts.slice(0, -numbers).join ':'
   98:   lineNo = Number lineText
   99:   endLine = if endText then Number endText else undefined
   100:   if not Number.isFinite(lineNo) or lineNo < 1
   101:     throw new Error "add: invalid line number \"#{lineText}\""
   102:   if endLine isnt undefined and (not Number.isFinite(endLine) or endLine < lineNo)
   103:     throw new Error "add: invalid end line \"#{endText}\" (must be ≥ start line #{lineNo})"
   104:   { filePath, lineNo, endLine }
```


## [Read like a browser](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L110)

`TextDecoder` drops a byte-order mark and never throws on odd bytes. The Deno build read files this way, so match ids stay the same.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L110)
```text
   107: # Read as UTF-8 the way a browser would: a byte-order mark at the start is
   108: # dropped, and bytes that are not UTF-8 become U+FFFD instead of an error.
   109: # Ref: https://developer.mozilla.org/en-US/docs/Web/API/TextDecoder/TextDecoder
   110: readSourceFile = (filePath) -> new TextDecoder().decode fs.readFileSync filePath
   111: 
   112: # Scenario: Capture one line with three lines either side
   113: # Scenario: Capture near the top of a file
```


## [The capture window](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L124)

One line keeps three lines either side; a range is kept exactly. A file that ends in a line break has one more, empty, line, and it counts.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L124)
```text
   124: buildMatchFromCapture = (filePath, fileText, lineNo, endLine) ->
   125:   allLines = fileText.split /\r?\n/
   126:   target = lineNo - 1
   127:   start = if endLine then target else Math.max 0, target - CONTEXT_LINES_BEFORE
   128:   stop = if endLine then endLine - 1 else Math.min allLines.length - 1, target + CONTEXT_LINES_AFTER
   129:   if target < 0 or target >= allLines.length
   130:     throw new Error "add: line #{lineNo} out of range (file has #{allLines.length} lines)"
   131:   if endLine isnt undefined and endLine > allLines.length
   132:     throw new Error "add: end line #{endLine} out of range (file has #{allLines.length} lines)"
   133:   contextLines = allLines.slice start, stop + 1
   134:   {
   135:     # One line is stored as itself. A range is stored as the whole slice:
   136:     # it is a different thing from a single capture of its first line, and
   137:     # the two get different ids (see `generateContentBasedId`).
   138:     line: if endLine then contextLines.join '\n' else allLines[target]
   139:     file_path: filePath
   140:     file_name: path.basename filePath
   141:     line_no: lineNo
   142:     grep_meta: JSON.stringify
   143:       context_lines: contextLines
   144:       context_start_line: start + 1
   145:       matched_index_in_context: lineNo - (start + 1)
   146:       language: detectLanguage filePath
   147:   }
```


## [Language by extension](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L150)

Only the word after the code fence. An extension that is not listed is `text`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L150)
```text
   150: LANGUAGES =
   151:   '.ts': 'typescript', '.tsx': 'typescript'
   152:   '.js': 'javascript', '.jsx': 'javascript', '.mjs': 'javascript', '.cjs': 'javascript'
   153:   '.py': 'python', '.rb': 'ruby', '.go': 'go', '.rs': 'rust'
   154:   '.sh': 'bash', '.bash': 'bash', '.zsh': 'bash'
   155:   '.sql': 'sql', '.md': 'markdown', '.json': 'json'
   156:   '.yaml': 'yaml', '.yml': 'yaml', '.toml': 'toml'
   157:   '.html': 'html', '.css': 'css', '.scss': 'scss'
   158:   '.c': 'c', '.h': 'c', '.cpp': 'cpp', '.cc': 'cpp', '.hpp': 'cpp'
   159:   '.java': 'java', '.kt': 'kotlin', '.swift': 'swift', '.php': 'php'
   160: 
   161: # Scenario: The language follows the file extension
   162: detectLanguage = (filePath) -> LANGUAGES[path.extname(filePath).toLowerCase()] ? 'text'
```


## [Six stages, in order](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L249)

The list is built when it is called, so each stage can be defined further down. Read the stage names top to bottom and you have the story.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L249)
```text
   249: saveMatch = (ctx, deps) ->
   250:   runStages ctx, deps, [
   251:     enrichWithGitInfo
   252:     generateContentBasedId
   253:     insertMatchRow
   254:     insertStepContentRow
   255:     ensureContainingFlow
   256:     insertFlowMatchLink
   257:   ]
```


## [What runs the stages](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L43)

Two checks that pay for themselves in CoffeeScript: a misspelt stage is `undefined`, and a stage that ends in a loop returns the loop, not the context.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L43)
```text
   43: runStages = (ctx, deps, stages) ->
   44:   for stage, index in stages
   45:     unless typeof stage is 'function'
   46:       throw new TypeError "runStages: stage #{index + 1} of #{stages.length} is not a function"
   47:     ctx = stage ctx, deps
   48:     unless ctx? and typeof ctx is 'object'
   49:       throw new TypeError "runStages: stage `#{stage.name or index + 1}` did not return its context"
   50:   ctx
```


## [Its place in the flow](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L350)

The step goes on the end. A step with a title or note is stored as a note that also points at its match, so both are drawn.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L350)
```text
   350: insertFlowMatchLink = (ctx) ->
   351:   row = ctx.db.get 'SELECT COUNT(*) AS count FROM flow_matches WHERE flows_id = ? AND archived = 0', [ctx.flowId]
   352:   flowMatchId = crypto.randomUUID()
   353:   ctx.db.run """
   354:     INSERT INTO flow_matches
   355:     (id, flows_id, matches_id, order_index, content_kind, content_id, archived)
   356:     VALUES (?, ?, ?, ?, ?, ?, 0)
   357:   """, [
   358:     flowMatchId, ctx.flowId, ctx.resultMatchId, row?.count ? 0
   359:     (if ctx.stepContentId then 'note' else 'match'), ctx.stepContentId ? ctx.resultMatchId
   360:   ]
   361:   { ctx..., flowMatchId }
```


## [The line other programs parse](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L366)

Skills cut the flow id out of this line with `grep -oE 'flow [0-9a-f-]{36}'`. Its shape is a promise.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L366)
```text
   366: savedLine = (saved, input) ->
   367:   line = "Saved match #{saved.resultMatchId} → flow #{saved.flowId} (step #{saved.flowMatchId})"
   368:   line += " title=\"#{input.title}\"" if input.title
   369:   line += " desc=\"#{input.desc.slice 0, 60}#{if input.desc.length > 60 then '…' else ''}\"" if input.desc
   370:   line
```


## [Held to its promise](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L87)

The real `grep` is run on the real output, before anything is normalised.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L87)
```text
   87:       it 'the saved line gives up its flow id to the skills\' grep', ->
   88:         assert.match raw['add-first'].stdout, /^Saved match [0-9a-f]{32} → flow [0-9a-f-]{36} \(step [0-9a-f-]{36}\)\n$/
   89:         grep = spawnSync 'grep', ['-oE', 'flow [0-9a-f-]{36}'], { input: raw['add-first'].stdout, encoding: 'utf8' }
   90:         assert.match grep.stdout, /^flow [0-9a-f-]{36}\n$/
```

