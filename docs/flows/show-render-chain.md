# show-render-chain

> Auto-created flow for match

## [Markdown, no heading links](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L901)

In a terminal a long URL in a heading breaks across lines. The file and line are printed plainly under the heading instead.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L901)
```text
   901: showFlow = (input, deps) ->
   902:   throw new Error 'show: missing <flowId> argument' unless input.flow
   903:   db = openDb deps
   904:   aggregate = loadAggregate db, resolveFlowId db, input.flow
   905:   return { stdout: "#{JSON.stringify aggregate, null, 2}\n" } if input.json
   906:   return { stdout: rawSummary aggregate } if input.raw
   907:   showInTerminal generateFlowMarkdown(aggregate, { export: no, noInlineLinks: yes }), deps
```


## [The flow as Markdown](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L297)

Name, description, then each step: heading, note, code. Shared with `way export`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L297)
```text
   297: generateFlowMarkdown = (aggregate, options = {}) ->
   298:   markdown = "# #{jpGet(aggregate, P.flowName) ? 'Untitled flow'}\n"
   299:   description = jpGet aggregate, P.flowDescription
   300:   markdown += "\n> #{description}\n" if description
   301:   steps = jpGet(aggregate, P.matches) ? []
   302:   return markdown + '\n_No matches found for this flow._' unless steps.length
   303:   for step, index in steps
   304:     markdown += stepHeading step, index + 1, options
   305:     markdown += "\n\n#{step.step_content.body}" if step.step_content?.body
   306:     meta = parseGrepMeta step.match?.grep_meta
   307:     if meta
   308:       markdown += '\n\n'
   309:       markdown += if Array.isArray meta.context_lines then contextBlock step, meta, options else legacyBlock meta
   310:     markdown += '\n'
   311:   markdown
```


## [Three link styles](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L253)

No link for the terminal, a GitHub link for export, or a link to the file itself.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L253)
```text
   253: stepHeading = (step, number, options) ->
   254:   heading = if step.step_content?.title then String step.step_content.title else "Step #{number}"
   255:   return "\n## #{heading}" if options.noInlineLinks
   256:   if options.export
   257:     link = githubLink step
   258:     return if link then "\n## [#{heading}](#{link})" else "\n## #{heading}"
   259:   file = step.match?.file_path
   260:   return "\n## #{heading}" unless file
   261:   line = step.match.line_no
   262:   linePart = if line and Number.isFinite Number line then "#L#{line}" else ''
   263:   "\n## [#{heading}](/#{encodeURI file.split(/[\\\/]/).join('/') + linePart})"
```


## [Numbered code lines](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L267)

Each stored line with its number. Above it, the file and line for the terminal, or a GitHub link for export.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L267)
```text
   267: contextBlock = (step, meta, options) ->
   268:   line = step.match?.line_no
   269:   lines = meta.context_lines
   270:   start = meta.context_start_line ? (if line then Math.max 1, line - Math.floor lines.length / 2 else 1)
   271:   out = ''
   272:   if options.export
   273:     link = githubLink step
   274:     out += "\n\n[View on GitHub](#{link})" if link
   275:   else
   276:     file = step.match?.repo_relative_file_path or step.match?.file_path
   277:     out += "#{file} +#{meta.line or line or 1}" if file
   278:   out += "\n```#{meta.language or 'text'}\n"
   279:   for text, index in lines
   280:     out += "   #{start + index}: #{String(text or '').replace /\r?\n$/, ''}\n"
   281:   out + '```\n'
```


## [glow, then bat](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L320)

glow is given no width: its `-w` is the width to draw at, and a large value pads every line with spaces.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L320)
```text
   320: EXTERNAL_RENDERERS =
   321:   glow: ['-']
   322:   bat: ['-l', 'md', '--style=plain', '--paging=never', '--wrap=never']
```


## [The fallback chain](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L340)

glow, bat, built in, then the Markdown as it stands. The worst case is what `console.log` would have done anyway.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L340)
```text
   340: showInTerminal = (markdown, deps) ->
   341:   for name, args of EXTERNAL_RENDERERS
   342:     return {} if deps.run(name, args, { input: markdown, inherit: yes }).ok
   343:   try
   344:     rendered = (deps.renderer ? renderInProcess) markdown, 100
   345:     { stdout: if rendered.endsWith '\n' then rendered else "#{rendered}\n" }
   346:   catch err
   347:     stderr: "[render] in-process renderer failed (#{err?.message ? err}); falling back to raw output.\n"
   348:     stdout: "#{markdown}\n"
```


## [Loaded only when needed](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L328)

`marked-terminal` brings highlight.js with it. Requiring it here keeps `way add` and `way list` quick.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L328)
```text
   328: renderInProcess = (markdown, width) ->
   329:   { Marked } = require 'marked'
   330:   { markedTerminal } = require 'marked-terminal'
   331:   new Marked(markedTerminal { width, reflowText: no }).parse markdown
```


## [Each fallback, on record](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/steps.coffee#L72)

Stand-ins for glow and bat can be made to fail, so the recorded session reaches every rung of the chain.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden/steps.coffee#L72)
```text
   72: GLOW_FAILS = { GOLDEN_GLOW: 'fail' }
   73: BOTH_FAIL = { GOLDEN_GLOW: 'fail', GOLDEN_BAT: 'fail' }
```

