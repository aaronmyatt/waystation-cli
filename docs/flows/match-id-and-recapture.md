# match-id-and-recapture

> Auto-created flow for match

## [Git context first](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L261)

The commit is part of the id, so git is asked before the id is worked out.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L261)
```text
   261: enrichWithGitInfo = (ctx, deps) ->
   262:   info = getGitInfo path.dirname(ctx.match.file_path), ctx.match.file_path, deps
   263:   match = {
   264:     ctx.match...
   265:     git_repo_root: parseGitHubRepo(info.remoteUrl) or info.repoRoot
   266:     git_commit_sha: info.commitSha
   267:     git_branch: info.branch
   268:     repo_relative_file_path: info.repoRelativePath ? ctx.match.file_path
   269:   }
   270:   { ctx..., match }
```


## [The id is the content](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L276)

sha256 of `line|file_path|commit`, cut to 32 characters. The same line at the same commit is the same row on every machine, with no coordination.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L276)
```text
   276: generateContentBasedId = (ctx) ->
   277:   content = "#{ctx.match.line}|#{ctx.match.file_path}|#{ctx.match.git_commit_sha or 'unknown'}"
   278:   id = crypto.createHash('sha256').update(content).digest('hex').slice 0, 32
   279:   { ctx..., match: { ctx.match..., id } }
```


## [Meeting your own id](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L286)

A second capture of the same line collides with itself. The row is kept and the fields that can fairly change are written again: context, line number, path.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L286)
```text
   286: insertMatchRow = (ctx) ->
   287:   match = ctx.match
   288:   ctx.db.run """
   289:     INSERT INTO matches
   290:     (id, line, file_path, repo_relative_file_path, file_name, line_no,
   291:      grep_meta, git_repo_root, git_commit_sha, git_branch)
   292:     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
   293:     ON CONFLICT(id) DO UPDATE SET
   294:       grep_meta = excluded.grep_meta,
   295:       line_no = excluded.line_no,
   296:       repo_relative_file_path = excluded.repo_relative_file_path,
   297:       file_name = excluded.file_name,
   298:       updated_at = CURRENT_TIMESTAMP
   299:   """, [
   300:     match.id, match.line, match.file_path, match.repo_relative_file_path ? null, match.file_name
   301:     match.line_no, match.grep_meta ? null, match.git_repo_root ? null
   302:     match.git_commit_sha ? null, match.git_branch ? null
   303:   ]
   304:   { ctx..., resultMatchId: match.id }
```


## [The index behind it](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/schema.sql#L44)

The table also refuses two rows for one `(line, file_path, commit)`. The id and this index say the same thing twice.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/schema.sql#L44)
```sql
   41: -- FIX: adding git_commit_sha here means that if the same line is added in a new commit, it will be considered a different match
   42: -- but if the same line is added in a different flow in the same commit, it will
   43: -- be considered the same match.
   44: CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_match_location ON matches (line, file_path, git_commit_sha);
   45: 
   46: -- Table: flow_matches
   47: CREATE TABLE
```


## [A note is its own row](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L309)

Titles and notes live in `step_contents`, apart from the code they describe, so one match can carry different notes in different flows.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L309)
```text
   309: insertStepContentRow = (ctx) ->
   310:   return ctx unless ctx.stepTitle or ctx.stepDesc
   311:   id = crypto.randomUUID()
   312:   ctx.db.run """
   313:     INSERT INTO step_contents (id, kind, title, body, created_at, updated_at)
   314:     VALUES (?, 'note', ?, ?, datetime('now'), datetime('now'))
   315:   """, [id, ctx.stepTitle ? null, ctx.stepDesc ? null]
   316:   { ctx..., stepContentId: id }
```


## [No flow given, one is made](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L321)

The first waypoint starts a flow named after the moment it was made. `--flow` is not checked: an id no flow has is accepted. That is a `@todo` scenario.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L321)
```text
   321: ensureContainingFlow = (ctx, deps) ->
   322:   return ctx if ctx.flowId
   323:   flowId = insertFlow ctx.db,
   324:     name: "New Flow #{deps.now().toISOString()}"
   325:     description: 'Auto-created flow for match'
   326:     git_repo_root: ctx.match.git_repo_root
   327:     git_commit_sha: ctx.match.git_commit_sha
   328:     git_branch: ctx.match.git_branch
   329:     local_only: ctx.defaultLocalOnly ? no
   330:   { ctx..., flowId }
```


## [Checked on real rows](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L92)

The id is worked out again from each stored row. If the formula ever changed, every existing id would stop matching.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/golden.test.coffee#L92)
```text
   92:       it 'a match id is sha256 of line|file_path|commit, cut to 32 characters', ->
   93:         assert.ok write.rawRows.matches.length >= 6
   94:         for match in write.rawRows.matches
   95:           content = "#{match.line}|#{match.file_path}|#{match.git_commit_sha or 'unknown'}"
   96:           # https://nodejs.org/api/crypto.html#cryptocreatehashalgorithm-options
   97:           assert.equal match.id, crypto.createHash('sha256').update(content).digest('hex')[...32]
```

