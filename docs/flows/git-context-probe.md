# git-context-probe

> Auto-created flow for match

## [One question to git](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L180)

Returns what was printed, or undefined. A folder that is not a checkout is an everyday answer here, not an error.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L180)
```text
   180: probe = (deps, cwd, command, args) ->
   181:   result = deps.run command, args, { cwd, timeout: GIT_TIMEOUT_MS }
   182:   return undefined unless result.ok
   183:   result.stdout.trim() or undefined
```


## [Five seconds, then killed](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L99)

gh can hang on a network call. No single probe may hold up `way add` for longer than the timeout.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/cli.coffee#L99)
```text
   99:     timeout: options.timeout
   100:     killSignal: 'SIGKILL'
```


## [Is this a checkout?](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L189)

Two questions settle it. After that, a commit, a branch and a remote are each found on their own, so one missing answer does not lose the others.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L189)
```text
   189: getGitInfo = (dir, filePath, deps) ->
   190:   git = (args...) -> probe deps, dir, 'git', args
   191:   return NO_GIT_INFO unless git('rev-parse', '--is-inside-work-tree') is 'true'
   192:   top = git 'rev-parse', '--show-toplevel'
   193:   return NO_GIT_INFO unless top
   194:   commitSha = git('rev-parse', 'HEAD') or git('rev-parse', '--short', 'HEAD') or 'unknown'
   195:   branch = findBranch git
   196:   remoteUrl = findRemoteUrl git, (args...) -> probe deps, dir, 'gh', args
   197:   {
   198:     repoRoot: parseGitHubRepo(remoteUrl) or top
   199:     commitSha
   200:     branch
   201:     remoteUrl
   202:     repoRelativePath: relativeToRepo top, filePath
   203:   }
```


## [Three tries for a branch](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L206)

A detached HEAD answers `HEAD`, which is not a branch. Two more forms are tried before giving up.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L206)
```text
   206: findBranch = (git) ->
   207:   branch = git 'rev-parse', '--abbrev-ref', 'HEAD'
   208:   branch = git 'symbolic-ref', '--short', 'HEAD' if not branch or branch is 'HEAD'
   209:   branch = git 'describe', '--all', '--exact-match' if not branch or branch is 'HEAD'
   210:   branch or 'unknown'
```


## [Five sources for the remote](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L217)

gh first, because it gives a clean https address whatever the remote is called. The rest are plain git, for when gh is missing or not signed in.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L217)
```text
   217: findRemoteUrl = (git, gh) ->
   218:   url = gh 'repo', 'view', '--json', 'url', '-q', '.url'
   219:   unless url
   220:     nameWithOwner = gh 'repo', 'view', '--json', 'nameWithOwner', '-q', '.nameWithOwner'
   221:     url = "https://github.com/#{nameWithOwner}" if nameWithOwner
   222:   url or= git 'remote', 'get-url', 'origin'
   223:   url or= git 'config', '--get', 'remote.origin.url'
   224:   return url if url
   225:   first = git('remote')?.split('\n')[0]
   226:   if first then git 'remote', 'get-url', first else undefined
```


## [owner/repo or nothing](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L230)

Both https and ssh addresses. The short form is what GitHub links are built from.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L230)
```text
   230: parseGitHubRepo = (remoteUrl) ->
   231:   return undefined unless remoteUrl
   232:   found = remoteUrl.match /github\.com[\/:]([^\/]+)\/([^\/\.]+)/
   233:   if found then "#{found[1]}/#{found[2]}" else undefined
```


## [Paths that climb out](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L239)

git reports the real folder. A file named through a symbolic link then sits outside it, and its full path is kept instead.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L239)
```text
   239: relativeToRepo = (top, filePath) ->
   240:   return undefined unless top and filePath
   241:   relative = path.relative(top, filePath).replace /\\/g, '/'
   242:   if relative.startsWith '..' then undefined else relative
```


## [Outside any repository](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L170)

The commit and branch are the word `unknown`, not empty. That word is hashed into the match id.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L170)
```text
   170: NO_GIT_INFO =
   171:   repoRoot: undefined
   172:   commitSha: 'unknown'
   173:   branch: 'unknown'
   174:   remoteUrl: undefined
   175:   repoRelativePath: undefined
```


## [The order, tested](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L248)

A scripted stand-in for `deps.run` keeps every call, so the test can say which sources were asked and where the asking stopped.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/tests/big.test.coffee#L248)
```text
   248:   'The remote is found by trying five sources in order': ->
   249:     withServerFile ({ world, db }) ->
   250:       fake = scriptedGit { IN_A_CHECKOUT(world.home)..., 'git remote get-url origin': 'git@github.com:acme/demo.git' }
   251:       way.addWaypoint { spec: 'src/server.ts:5' }, world.depsWith { run: fake.run }
   252:       assert.deepEqual fake.calls[4..], [
   253:         'gh repo view --json url -q .url'
   254:         'gh repo view --json nameWithOwner -q .nameWithOwner'
   255:         'git remote get-url origin'
   256:       ]
   257:       assert.equal storedMatch(db).git_repo_root, 'acme/demo'
```

