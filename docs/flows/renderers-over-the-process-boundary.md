# renderers-over-the-process-boundary

> Auto-created flow for match

## [The story points away](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L732)

The renderers are separate programs. They never load the big file or open the database.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L732)
```text
   732: # Feature: Render a flow to other formats
   733: #
   734: # Done by separate programs, the scripts in scripts/render/coffee/. They are
   735: # not `way` commands and never load this file or open the database: each
   736: # one runs `way export <flow> --json` and lays out the view that prints
   737: # (`toFlowView`, under Export a flow). The work of this story that is in
   738: # this file is that view.
```


## [Ask way, never the database](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/_flow.coffee#L93)

One fetch, shared by every script. `-` reads the same JSON from stdin, so a script also sits at the end of a pipe.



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


## [One command line for all](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/_flow.coffee#L66)

A flow, `-o`, `--db`, and whatever a script adds of its own.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/_flow.coffee#L66)
```text
   66: readArgs = (usage, extra = {}) ->
   67:   try
   68:     { values, positionals } = parseArgs
   69:       args: process.argv[2..]
   70:       options: { BASE_OPTIONS..., extra... }
   71:       allowPositionals: true
   72:   catch err
   73:     fail "#{err.message}\n\n#{usage}"
   74:   if values.help
   75:     console.log usage
   76:     process.exit 0
   77:   fail "expected exactly one <flowId>\n\n#{usage}" unless positionals.length is 1
   78:   { flowId: positionals[0], values }
```


## [HTML: one page, nothing fetched](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/html.coffee#L382)

Styles and script are inside the page, so it needs nothing else and opens straight from a file.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/html.coffee#L382)
```text
   382: renderHtml = (flow, opts = {}) ->
   383:   highlight = opts.highlight ? true
   384:   desc = if flow.description then """<p class="desc">#{spansToHtml flow.descriptionSpans}</p>""" else ''
   385:   credits = [flow.repo, if flow.updatedAt then "updated #{flow.updatedAt}" else null]
   386:     .filter(Boolean).map((v) -> escapeHtml String(v)).join(' · ')
   387:   [
   388:     '<!doctype html>'
   389:     '<html lang="en">'
   390:     '<head>'
   391:     '<meta charset="utf-8">'
   392:     '<meta name="viewport" content="width=device-width, initial-scale=1">'
   393:     '<meta name="color-scheme" content="light dark">'
   394:     "<title>#{escapeHtml flow.name}</title>"
   395:     '<style>'
   396:     CSS
   397:     pageCss(flow, opts.paper ? 'A4')
   398:     '</style>'
   399:     '</head>'
   400:     '<body>'
   401:     '<div class="page">'
   402:     railHtml(flow)
   403:     '<main>'
   404:     '<header>'
   405:     '<p class="eyebrow">Waystation flow</p>'
   406:     "<h1>#{escapeHtml flow.name}</h1>"
   407:     desc
   408:     metaHtml(flow)
   409:     '</header>'
   410:     '<ol class="steps">'
   411:     (stepHtml(s, highlight) for s in flow.steps).join('\n')
   412:     '</ol>'
   413:     "<footer>Waystation flow#{if credits then " · #{credits}" else ''}</footer>"
   414:     '</main>'
   415:     '</div>'
   416:     '</body>'
   417:     '</html>'
   418:     ''
   419:   ].join '\n'
```


## [Marp: a slide per step](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/marp.coffee#L392)

Title, a route slide that links to every step, then the steps.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/marp.coffee#L392)
```text
   392: renderMarp = (flow, opts = {}) ->
   393:   max = opts.maxLines ? 14
   394:   style = for line in THEME_CSS.split('\n')
   395:     if line then "  #{line}" else ''
   396:   front = [
   397:     '---'
   398:     'marp: true'
   399:     "theme: #{opts.theme ? 'default'}"
   400:     'size: 16:9'
   401:     'paginate: true'
   402:     # JSON.stringify yields a valid double-quoted YAML scalar.
   403:     "title: #{JSON.stringify flow.name}"
   404:     "footer: #{JSON.stringify noHtml(flow.name)}"
   405:     'style: |'
   406:     style...
   407:     '---'
   408:   ].join '\n'
   409: 
   410:   perStep = (stepSlides(s, max) for s in flow.steps)
   411:   # Slide number of each step's first slide, for the route's links: after the
   412:   # title slide and the route slides.
   413:   next = 1 + routeCount(flow.steps.length) + 1
   414:   positions = for stepDeck in perStep
   415:     at = next
   416:     next += stepDeck.length
   417:     at
   418:   deck = [titleSlide(flow), routeSlides(flow, positions)..., perStep.flat()...]
   419:   # The front matter's closing `---` already opens the first slide, so only
   420:   # the slides themselves are joined with rulers.
   421:   front + '\n\n' + deck.join('\n\n---\n\n') + '\n'
```


## [Trim around the focal line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/marp.coffee#L250)

A slide has a fixed height. A long listing is cut to a window around the line that matters.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/marp.coffee#L250)
```text
   250: windowLines = (step, max) ->
   251:   return { lines: step.lines, cut: false, start: 0 } if step.lines.length <= max
   252:   centre = if step.hitIndex >= 0 then step.hitIndex else 0
   253:   start = Math.max 0, Math.min(centre - Math.floor(max / 2), step.lines.length - max)
   254:   { lines: step.lines.slice(start, start + max), cut: true, start }
```


## [Typst: hand over data](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/typst.coffee#L53)

The layout lives in the templates. The script only passes the view across and runs `typst`.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/typst.coffee#L53)
```text
   53: compilePdf = (data, out, opts = {}) ->
   54:   # Typst only reads files under its project root, so the data and the
   55:   # templates are gathered in one throwaway folder and compiled from there.
   56:   dir = fs.mkdtempSync path.join(os.tmpdir(), 'way-typst-')
   57:   try
   58:     fs.writeFileSync path.join(dir, 'flow.json'), data
   59:     for name in TEMPLATES
   60:       fs.copyFileSync path.join(TEMPLATE_DIR, name), path.join(dir, name)
   61:     args = ['compile', '--input', 'flow=flow.json']
   62:     args.push '--input', "accent=#{opts.accent}" if opts.accent
   63:     args.push '--input', "font=#{opts.font}" if opts.font
   64:     args.push 'flow.typ', out
   65:     res = spawnSync 'typst', args, { cwd: dir, encoding: 'utf8' }
   66:     if res.error
   67:       missing = res.error.code is 'ENOENT'
   68:       fail if missing then 'cannot find `typst` (https://typst.app/open-source/#download)' else res.error.message
   69:     fail res.stderr.trim() unless res.status is 0
   70:     # Typst warns on stderr even when it succeeds; pass that on.
   71:     console.error res.stderr.trim() if res.stderr.trim()
   72:   finally
   73:     fs.rmSync dir, { recursive: true, force: true }
   74:   return
```


## [Mermaid: boxes by file](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/mermaid.coffee#L72)

A node per step, boxed by file, so a file the route returns to shows both stops.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/mermaid.coffee#L72)
```text
   72: renderMermaid = (flow, opts = {}) ->
   73:   out = [
   74:     # `%%` starts a comment line, so the name must stay on one line.
   75:     "%% Waystation flow: #{flow.name.replace /\s+/g, ' '}"
   76:     "flowchart #{opts.direction ? 'TD'}"
   77:   ]
   78: 
   79:   # One box per file, in the order the route first visits them.
   80:   for file, i in flow.files
   81:     out.push """  subgraph f#{i + 1}["#{escapeLabel file}"]"""
   82:     out.push "    #{nodeLine s}" for s in flow.steps when s.file is file
   83:     out.push '  end'
   84:   out.push "  #{nodeLine s}" for s in flow.steps when not s.file
   85: 
   86:   # The route itself: each step to the one after it.
   87:   out.push "  s#{i} --> s#{i + 1}" for i in [1...flow.steps.length] by 1
   88: 
   89:   # GitHub's own renderer ignores `click` (it runs Mermaid at its strict
   90:   # security level); other viewers follow the links.
   91:   if opts.links ? true
   92:     out.push """  click s#{s.n} href "#{s.url}" _blank""" for s in flow.steps when s.url
   93: 
   94:   diagram = out.join('\n') + '\n'
   95:   if opts.fenced then '```mermaid\n' + diagram + '```\n' else diagram
```


## [CodeTour: a step per waypoint](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/codetour.coffee#L74)

The same route, replayable inside VS Code.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/codetour.coffee#L74)
```text
   74: buildCodeTour = (flow, opts = {}) ->
   75:   # A key is only set when it has a value, so the ones with none are left
   76:   # out, and the rest come out in reading order.
   77:   tour = { $schema: 'https://aka.ms/codetour-schema', title: flow.name }
   78:   tour.description = flow.description if flow.description
   79:   tour.ref = flow.commit if (opts.pinRef ? true) and flow.commit
   80:   tour.steps = (tourStep s for s in flow.steps)
   81:   tour
```


## [Every format at once](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/render.coffee#L196)

`render.coffee all` writes each format, and skips the ones whose tool is not installed.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/scripts/render/coffee/render.coffee#L196)
```text
   196: renderAll = (flow, outDir) ->
   197:   slug = slugify flow.name
   198:   typstDir = path.join outDir, 'typst'
   199:   fs.mkdirSync path.join(typstDir, 'cards'), { recursive: true }
   200:   write = (name, text) ->
   201:     fs.writeFileSync path.join(outDir, name), text
   202:     console.log "  wrote #{path.join outDir, name}"
   203: 
   204:   write "#{slug}.html", renderHtml flow
   205:   # The PDF is the HTML page printed: one layout for screen and paper.
   206:   pdf = path.join outDir, "#{slug}.pdf"
   207:   console.log "  built #{pdf} (from the HTML)" if htmlToPdf path.join(outDir, "#{slug}.html"), pdf
   208:   write "#{slug}.mmd", renderMermaid flow
   209:   write "#{slug}.marp.md", renderMarp flow
   210:   write "#{slug}.tour", renderCodeTour flow
   211:   write path.join('typst', 'flow.json'), renderTypstData flow
   212: 
   213:   buildWithTypst slug, outDir, typstDir
   214: 
   215:   # Mermaid CLI: the route as an SVG.
   216:   if tryRun 'mmdc', ['-i', "#{slug}.mmd", '-o', "#{slug}.mmd.svg", '-b', 'transparent'], outDir
   217:     console.log "  built #{path.join outDir, "#{slug}.mmd.svg"}"
   218:   # Marp CLI: the deck as one HTML file. HTML needs no browser; a PDF or a
   219:   # PowerPoint would start one.
   220:   if tryRun 'marp', ["#{slug}.marp.md", '-o', "#{slug}.slides.html"], outDir
   221:     console.log "  built #{path.join outDir, "#{slug}.slides.html"}"
   222:   return
```


## [Held to the old output](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/render.test.coffee#L1068)

What the TypeScript renderers printed is kept in `tests/golden/render/`. Each script must still print it, byte for byte.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/render.test.coffee#L1068)
```text
   1068: describe 'The recorded TypeScript output', ->
   1069:   for input in INPUTS
```

