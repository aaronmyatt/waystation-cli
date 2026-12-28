# export-markdown-variants

> Auto-created flow for match

## [Flags are checked first](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L384)

Both refusals come before the database is opened.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L384)
```text
   384: exportFlow = (input, deps) ->
   385:   throw new Error 'export: missing <flowId> argument' unless input.flow
   386:   refuseJsonWithMarkdownFlags input
   387:   refusePrettyWithOut input
   388:   db = openDb deps
   389:   aggregate = loadAggregate db, resolveFlowId db, input.flow
   390:   if input.json then exportView aggregate, input, deps else exportMarkdown aggregate, input, deps
```


## [--json is a different output](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L436)

Not a variant of the Markdown. Flags that shape Markdown are refused beside it, not silently ignored.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L436)
```text
   436: refuseJsonWithMarkdownFlags = (input) ->
   437:   return unless input.json and (input.pretty or input.frontmatter or input.exportLinks is no)
   438:   throw new Error 'export: --json cannot be combined with --pretty, --frontmatter or ' +
   439:     '--no-export-links (those shape the Markdown output).'
```


## [No colour codes in files](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L395)

`--pretty` draws for a terminal. Its output does not belong in a `.md` file.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L395)
```text
   395: refusePrettyWithOut = (input) ->
   396:   return unless input.pretty and input.out
   397:   throw new Error 'export: --pretty cannot be combined with --out (ANSI escapes are not portable).'
```


## [Links on by default](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L406)

GitHub links unless `--no-export-links`. A file written with `--out` gets no final newline; stdout does.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L406)
```text
   406: exportMarkdown = (aggregate, input, deps) ->
   407:   markdown = generateFlowMarkdown aggregate,
   408:     export: input.exportLinks ? yes
   409:     noInlineLinks: input.pretty ? no
   410:   markdown = "#{addFrontmatter aggregate}\n#{markdown}" if input.frontmatter
   411:   if input.out
   412:     fs.writeFileSync path.resolve(deps.cwd, input.out), markdown
   413:     return { stdout: "Wrote #{input.out}\n" }
   414:   return showInTerminal markdown, deps if input.pretty
   415:   { stdout: "#{markdown}\n" }
```


## [The link, by branch](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L233)

This link names the branch, so it follows the branch. The JSON view pins the commit instead.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L233)
```text
   233: githubLink = (step) ->
   234:   match = step.match
   235:   return undefined unless match and match.git_repo_root and match.git_branch and match.file_path
   236:   file = match.repo_relative_file_path or match.file_path
   237:   "https://github.com/#{match.git_repo_root}/blob/#{match.git_branch}/#{file}#L#{match.line_no}"
```


## [Steps from older versions](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L285)

Before `context_lines`, context was stored as before, match and after. Those still draw.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L285)
```text
   285: legacyBlock = (meta) ->
   286:   out = ''
   287:   out += "> File: #{meta.file}\n" if meta.file
   288:   out += "> Line: #{meta.line}\n" if meta.line
   289:   if meta.raw and not meta.match and not meta.before and not meta.after
   290:     return out + "\n```text\n#{String(meta.raw).trim()}\n```\n"
   291:   out += "\n```#{meta.language or 'text'}\n"
   292:   out += "#{String(meta[part]).trim()}\n" for part in ['before', 'match', 'after'] when meta[part]
   293:   out + '```\n'
```


## [The whole flow in one line](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L420)

A few fields a person can read, then the full aggregate as JSON: the same data `way show --json` prints.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L420)
```text
   420: addFrontmatter = (aggregate) ->
   421:   flow = aggregate.flow
   422:   [
   423:     '---'
   424:     "id: #{JSON.stringify flow.id ? ''}"
   425:     "name: #{JSON.stringify flow.name ? ''}"
   426:     "local_only: #{flow.local_only ? false}"
   427:     "created_at: #{JSON.stringify flow.created_at ? ''}"
   428:     "updated_at: #{JSON.stringify flow.updated_at ? ''}"
   429:     "flow: #{JSON.stringify aggregate}"
   430:     '---'
   431:   ].join '\n'
```


## [A quirk kept on purpose](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L462)

With links off, the heading links to `//abs/path`: two slashes. The Deno build did this, and the port keeps what it did.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L462)
```text
   462:   'Leave links out with --no-export-links': ->
   463:     withBootExport { title: 'Boot' }, (world) ->
   464:       plain = exported world, { flow: 'Server boot', exportLinks: no }
   465:       assert.ok not plain.includes 'github.com'
   466:       assert.match plain, /\n## \[Boot\]\(\/\/work\/demo\/src\/server\.ts#L5\)\n/
   467:       assert.match plain, /\nsrc\/server\.ts \+5\n```typescript\n/
```

