# export-json-view

> Auto-created flow for match

## [The other output](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L443)

The view is for programs that draw a flow. It is the contract between `way` and every renderer.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L443)
```text
   443: exportView = (aggregate, input, deps) ->
   444:   json = JSON.stringify toFlowView(aggregate), null, 2
   445:   return { stdout: "#{json}\n" } unless input.out
   446:   fs.writeFileSync path.resolve(deps.cwd, input.out), "#{json}\n"
   447:   { stdout: "Wrote #{input.out}\n" }
```


## [A flow made flat](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L454)

Pure: plain data in, plain data out. Every field of the input may be missing, so a row from an older version fits.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L454)
```text
   454: toFlowView = (input) ->
   455:   flow = input.flow ? {}
   456:   steps = (toStepView step, index + 1 for step, index in input.matches ? [])
   457:   files = []
   458:   files.push step.file for step in steps when step.file and step.file not in files
   459:   description = flow.description?.trim() ? ''
   460:   {
   461:     name: flow.name?.trim() or 'Untitled flow'
   462:     description
   463:     descriptionSpans: parseInline description
   464:     repo: flow.git_repo_root ? null
   465:     branch: flow.git_branch ? null
   466:     commit: flow.git_commit_sha ? null
   467:     updatedAt: flow.updated_at ? null
   468:     files
   469:     steps
   470:   }
```


## [Every key, always](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L475)

A step has all thirteen keys, null when unknown. A template language with no "if present" can read it.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L475)
```text
   475: toStepView = (input, n) ->
   476:   match = input.match
   477:   title = input.step_content?.title?.trim()
   478:   body = input.step_content?.body?.trim() ? ''
   479:   base = { n, body, blocks: parseBlocks body }
   480:   unless match and (match.repo_relative_file_path or match.file_path)
   481:     return {
   482:       base..., title: title or "Step #{n}", file: null, line: null, endLine: null, ref: null
   483:       url: null, lang: 'text', lines: [], startLine: 1, hitIndex: -1
   484:     }
   485:   file = match.repo_relative_file_path or match.file_path
   486:   line = Number(match.line_no) or 1
   487:   context = readContext(match) ? { lines: [], startLine: line, hitIndex: -1, lang: 'text' }
   488:   endLine = rangeEnd match, context
   489:   isRange = endLine isnt null
   490:   inBounds = 0 <= context.hitIndex < context.lines.length
   491:   {
   492:     base...
   493:     title: title or "#{match.file_name or file}:#{line}"
   494:     file, line, endLine
   495:     ref: "#{file}:#{line}#{if endLine then "-#{endLine}" else ''}"
   496:     url: stepUrl match, file, line, endLine
   497:     lang: context.lang
   498:     lines: context.lines
   499:     startLine: context.startLine
   500:     hitIndex: if isRange or not inBounds then -1 else context.hitIndex
   501:   }
```


## [Three stored shapes](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L535)

Context lines as written now, before/match/after text from older versions, or just the captured line.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L535)
```text
   535: readContext = (match) ->
   536:   lineNo = Number(match.line_no) or 1
   537:   meta = contextMeta match.grep_meta
   538:   lang = if typeof meta?.language is 'string' then meta.language else 'text'
   539:   if Array.isArray meta?.context_lines
   540:     lines = (String(text ? '').replace(/\r?\n$/, '') for text in meta.context_lines)
   541:     startLine = Number(meta.context_start_line) or Math.max 1, lineNo - Math.floor lines.length / 2
   542:     hit = meta.matched_index_in_context
   543:     return { lines, startLine, hitIndex: (if typeof hit is 'number' then hit else lineNo - startLine), lang }
   544:   if meta and (meta.before or meta.match or meta.after)
   545:     before = splitLines meta.before
   546:     lines = [before..., splitLines(meta.match)..., splitLines(meta.after)...]
   547:     return { lines, startLine: Math.max(1, lineNo - before.length), hitIndex: before.length, lang }
   548:   return { lines: match.line.split(/\r?\n/), startLine: lineNo, hitIndex: 0, lang } if match.line
   549:   undefined
```


## [Telling a range apart](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L506)

A range stores its whole slice as the match's line. That is the one sure sign.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L506)
```text
   506: rangeEnd = (match, context) ->
   507:   isRange = context.lines.length > 1 and match.line is context.lines.join '\n'
   508:   if isRange then context.startLine + context.lines.length - 1 else null
```


## [A link that pins the commit](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L513)

It still points at these lines after the branch moves on. Only made when the repository looks like `owner/name`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L513)
```text
   513: stepUrl = (match, file, line, endLine) ->
   514:   revision = match.git_commit_sha or match.git_branch
   515:   isSlug = !!match.git_repo_root and /^[\w.-]+\/[\w.-]+$/.test match.git_repo_root
   516:   return null unless isSlug and revision and match.repo_relative_file_path
   517:   "https://github.com/#{match.git_repo_root}/blob/#{revision}/#{encodeURI file}" +
   518:     "#L#{line}#{if endLine then "-L#{endLine}" else ''}"
```


## [Notes into blocks](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L558)

Paragraphs, lists and fenced code. Renderers that cannot draw Markdown get the note already taken apart.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L558)
```text
   558: parseBlocks = (body) ->
   559:   blocks = []
   560:   lines = body.split /\r?\n/
   561:   paragraph = []
   562:   flush = ->
   563:     blocks.push { t: 'p', spans: parseInline paragraph.join ' ' } if paragraph.length
   564:     paragraph = []
   565:   index = 0
   566:   while index < lines.length
   567:     line = lines[index]
   568:     fence = line.match /^\s*(`{3,})\s*(\S*)/
   569:     item = line.match(/^\s*[-*+]\s+(.*)$/) ? line.match /^\s*\d+[.)]\s+(.*)$/
   570:     if fence
   571:       flush()
   572:       index = fencedCode blocks, lines, index, fence
   573:     else if item
   574:       flush()
   575:       listItem blocks, item[1], if /^\s*\d/.test line then 'ol' else 'ul'
   576:     else if line.trim() then paragraph.push line.trim() else flush()
   577:     index += 1
   578:   flush()
   579:   blocks
```


## [Only safe links stay links](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L604)

A `javascript:` link becomes plain text. `_em_` is left out so names like `order_index` do not turn italic.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L604)
```text
   604: INLINE = /`([^`]+)`|\*\*([^*]+)\*\*|\*([^*\s][^*]*)\*|\[([^\]]+)\]\(([^)\s]+)\)/g
   605: 
   606: # Scenario: An unsafe link becomes plain text
   607: # Only http:, https:, mailto: and links with no scheme stay links.
   608: isSafeHref = (href) -> /^(https?:|mailto:)/i.test(href) or not /^[a-z][a-z0-9+.-]*:/i.test href
```


## [Where a renderer picks it up](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/_flow.coffee#L93)

The other side of the contract. It runs `way export <flow> --json` and refuses anything that is not the view.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/_flow.coffee#L93)
```text
   93: loadFlow = (flowId, opts = {}) ->
   94:   if flowId is '-'
   95:     # File descriptor 0 is stdin: https://nodejs.org/api/fs.html#fsreadfilesyncpath-options
   96:     text = fs.readFileSync 0, 'utf8'
   97:   else
   98:     args = ['export', flowId, '--json']
   99:     args.push '--db', opts.db if opts.db
   100:     bin = process.env.WAY_BIN or 'way'
   101:     res = spawnSync bin, args, { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 }
   102:     if res.error
   103:       missing = res.error.code is 'ENOENT'
   104:       fail if missing then "cannot find `#{bin}` (install waystation, or set WAY_BIN)" else res.error.message
   105:     # `way` explains itself on stderr, e.g. `Error: No flow found matching "x"`.
   106:     fail (res.stderr or res.stdout).trim() unless res.status is 0
   107:     text = res.stdout
   108:   try
   109:     flow = JSON.parse text
   110:   catch
   111:     fail 'the flow is not valid JSON'
   112:   # `way show --json` prints the stored rows (`matches`), not this view.
   113:   fail 'expected render-ready JSON: use `way export <flow> --json`' unless Array.isArray flow?.steps
   114:   flow
```

