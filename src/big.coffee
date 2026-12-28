# ──────────────────────────────────────────────────────────────────────────
# The big file: what `way` does, one story after another.
#
# HOW IT IS LAID OUT
#   • The stories are the capabilities folders: capabilities/<slug>/<slug>.feature.
#     Each has a section here, in folder order. A section opens with a
#     comment that is the word "Feature", a colon, and the story's name word
#     for word. Inside it every Rule of the story has a comment of the same
#     shape, in order, and a scenario may have one above the code it starts in.
#   • To find a story's code, search this file for its name, or run the finder:
#       npm run entry -- "Capture a range"
#   • A story is plain functions: (input, deps) in, a result out. `deps` holds
#     the outside world as plain values (see src/cli.coffee, `liveDeps`):
#       deps.openDb()   → { query, get, run, applySchema }   src/sqlite.coffee
#       deps.run(cmd, args, opts) → { ok, stdout, stderr }   a child process
#       deps.env, deps.cwd, deps.log
#     A test passes fakes in their place. Nothing here prints or exits.
#   • A multi-step story lists its stages at call time (`runStages ctx, deps,
#     [a, b, c]`), so a stage may be defined further down the file.
#   • Node built-ins are used as namespaces (`fs.`, `path.`), never unpacked,
#     so a local variable can never overwrite one.
#
# WHAT IS CHECKED (npm test)
#   • tests/big_file.test.coffee   every heading names a real story, Rule or
#                                  scenario; sections follow folder order;
#                                  helpers stay under half this file's size.
#   • tests/big_shape.test.coffee  functions stay short; no function assigns
#                                  to a top-level name; every function is
#                                  exported at the bottom.
#   • tests/big.test.coffee        each scenario runs as a test of the same name.
#
# WHAT LIVES ELSEWHERE, AND WHY
#   • src/big_helpers.coffee       code two or more stories call.
#   • src/cli.coffee               the edge and the dispatcher: reads the
#                                  command line, calls one story, prints the
#                                  result, sets the exit status.
#   • src/sqlite.coffee            third-party integration: drives the
#                                  `sqlite3` program.
#   • schema.sql                   the data model. The VS Code extension and
#                                  the backend read the same tables.
#   • scripts/render/coffee/       the renderers. They are separate programs
#                                  that read `way export <flow> --json`, so
#                                  they never load this file.
#   • bin/way                      three lines that start src/cli.coffee.
#
# References:
#   • The workflow:     https://github.com/aaronmyatt/bigolfile
#   • CoffeeScript 2:   https://coffeescript.org/
# ──────────────────────────────────────────────────────────────────────────

fs = require 'node:fs'
path = require 'node:path'
crypto = require 'node:crypto'
{
  runStages, jpGet, P, openDb
  resolveFlowId, loadAggregate, generateFlowMarkdown, showInTerminal
} = require './big_helpers'

# Feature: Add a waypoint
#
# `way add path:line` saves one stop on a route: the line, the code around
# it, and where it lives in git. The first waypoint starts a flow; later
# ones join it with --flow.
#
# The spec and the file are checked before the database is opened, so a
# mistyped command stores nothing and creates nothing.

addWaypoint = (input, deps) ->
  { filePath, lineNo, endLine } = parseAddSpec input.spec, deps.cwd
  match = buildMatchFromCapture filePath, readSourceFile(filePath), lineNo, endLine
  saved = saveMatch {
    db: openDb deps
    match
    flowId: input.flow
    defaultLocalOnly: input.localOnly
    stepTitle: input.title
    stepDesc: input.desc
  }, deps
  { stdout: "#{savedLine saved, input}\n" }

# Rule: A waypoint is a line or a range in a file

# How many lines to keep either side of a single line, like `grep -C 3`.
CONTEXT_LINES_BEFORE = 3
CONTEXT_LINES_AFTER = 3

# Scenario: A spec that is not path:line
# Scenario: A range that ends before it starts
# Read "path:line" or "path:start:end". The split is on the last one or two
# colons, so a colon inside the path is kept.
parseAddSpec = (spec, cwd = process.cwd()) ->
  throw new Error 'add: expected <path>:<line>[:<endLine>] argument' unless spec
  parts = spec.split ':'
  throw new Error "add: malformed spec \"#{spec}\" (expected <path>:<line>)" if parts.length < 2
  numbers = if parts.length >= 3 then 2 else 1
  [lineText, endText] = parts.slice -numbers
  filePath = path.resolve cwd, parts.slice(0, -numbers).join ':'
  lineNo = Number lineText
  endLine = if endText then Number endText else undefined
  if not Number.isFinite(lineNo) or lineNo < 1
    throw new Error "add: invalid line number \"#{lineText}\""
  if endLine isnt undefined and (not Number.isFinite(endLine) or endLine < lineNo)
    throw new Error "add: invalid end line \"#{endText}\" (must be ≥ start line #{lineNo})"
  { filePath, lineNo, endLine }

# Scenario: A file that cannot be read
# Read as UTF-8 the way a browser would: a byte-order mark at the start is
# dropped, and bytes that are not UTF-8 become U+FFFD instead of an error.
# Ref: https://developer.mozilla.org/en-US/docs/Web/API/TextDecoder/TextDecoder
readSourceFile = (filePath) -> new TextDecoder().decode fs.readFileSync filePath

# Scenario: Capture one line with three lines either side
# Scenario: Capture near the top of a file
# Scenario: Capture near the end of a file
# Scenario: Capture a range
# Scenario: A line past the end of the file
# Scenario: A range past the end of the file
# Build the row for `matches`. `grep_meta` is what `way show` and
# `way export` draw the code from; without it a step is a heading with
# nothing under it.
#
# A file that ends with a line break has one more, empty, line after it,
# and that line counts.
buildMatchFromCapture = (filePath, fileText, lineNo, endLine) ->
  allLines = fileText.split /\r?\n/
  target = lineNo - 1
  start = if endLine then target else Math.max 0, target - CONTEXT_LINES_BEFORE
  stop = if endLine then endLine - 1 else Math.min allLines.length - 1, target + CONTEXT_LINES_AFTER
  if target < 0 or target >= allLines.length
    throw new Error "add: line #{lineNo} out of range (file has #{allLines.length} lines)"
  if endLine isnt undefined and endLine > allLines.length
    throw new Error "add: end line #{endLine} out of range (file has #{allLines.length} lines)"
  contextLines = allLines.slice start, stop + 1
  {
    # One line is stored as itself. A range is stored as the whole slice:
    # it is a different thing from a single capture of its first line, and
    # the two get different ids (see `generateContentBasedId`).
    line: if endLine then contextLines.join '\n' else allLines[target]
    file_path: filePath
    file_name: path.basename filePath
    line_no: lineNo
    grep_meta: JSON.stringify
      context_lines: contextLines
      context_start_line: start + 1
      matched_index_in_context: lineNo - (start + 1)
      language: detectLanguage filePath
  }

# The word after the opening fence of a code block, by file extension.
LANGUAGES =
  '.ts': 'typescript', '.tsx': 'typescript'
  '.js': 'javascript', '.jsx': 'javascript', '.mjs': 'javascript', '.cjs': 'javascript'
  '.py': 'python', '.rb': 'ruby', '.go': 'go', '.rs': 'rust'
  '.sh': 'bash', '.bash': 'bash', '.zsh': 'bash'
  '.sql': 'sql', '.md': 'markdown', '.json': 'json'
  '.yaml': 'yaml', '.yml': 'yaml', '.toml': 'toml'
  '.html': 'html', '.css': 'css', '.scss': 'scss'
  '.c': 'c', '.h': 'c', '.cpp': 'cpp', '.cc': 'cpp', '.hpp': 'cpp'
  '.java': 'java', '.kt': 'kotlin', '.swift': 'swift', '.php': 'php'

# Scenario: The language follows the file extension
detectLanguage = (filePath) -> LANGUAGES[path.extname(filePath).toLowerCase()] ? 'text'

# Rule: A waypoint records where the code lives in git

# No single git or gh call may take longer than this.
GIT_TIMEOUT_MS = 5000

# Scenario: Capture outside any repository
NO_GIT_INFO =
  repoRoot: undefined
  commitSha: 'unknown'
  branch: 'unknown'
  remoteUrl: undefined
  repoRelativePath: undefined

# Ask git or gh one thing. Returns what it printed, trimmed, or undefined
# when it failed or printed nothing. These are probes: a folder that is not
# a checkout is an everyday answer, not an error.
probe = (deps, cwd, command, args) ->
  result = deps.run command, args, { cwd, timeout: GIT_TIMEOUT_MS }
  return undefined unless result.ok
  result.stdout.trim() or undefined

# Scenario: Capture inside a GitHub repository
# Scenario: Capture inside this repository
# What git knows about the folder a file is in.
# Ref: https://git-scm.com/docs/git-rev-parse
getGitInfo = (dir, filePath, deps) ->
  git = (args...) -> probe deps, dir, 'git', args
  return NO_GIT_INFO unless git('rev-parse', '--is-inside-work-tree') is 'true'
  top = git 'rev-parse', '--show-toplevel'
  return NO_GIT_INFO unless top
  commitSha = git('rev-parse', 'HEAD') or git('rev-parse', '--short', 'HEAD') or 'unknown'
  branch = findBranch git
  remoteUrl = findRemoteUrl git, (args...) -> probe deps, dir, 'gh', args
  {
    repoRoot: parseGitHubRepo(remoteUrl) or top
    commitSha
    branch
    remoteUrl
    repoRelativePath: relativeToRepo top, filePath
  }

# The branch name, with two more tries for a checkout that is not on one.
findBranch = (git) ->
  branch = git 'rev-parse', '--abbrev-ref', 'HEAD'
  branch = git 'symbolic-ref', '--short', 'HEAD' if not branch or branch is 'HEAD'
  branch = git 'describe', '--all', '--exact-match' if not branch or branch is 'HEAD'
  branch or 'unknown'

# Scenario: The remote is found by trying five sources in order
# gh goes first because it gives a clean https address whatever the remote
# is called; the rest are plain git, for when gh is missing or not signed in.
# Ref: https://cli.github.com/manual/gh_repo_view
# Ref: https://git-scm.com/docs/git-remote
findRemoteUrl = (git, gh) ->
  url = gh 'repo', 'view', '--json', 'url', '-q', '.url'
  unless url
    nameWithOwner = gh 'repo', 'view', '--json', 'nameWithOwner', '-q', '.nameWithOwner'
    url = "https://github.com/#{nameWithOwner}" if nameWithOwner
  url or= git 'remote', 'get-url', 'origin'
  url or= git 'config', '--get', 'remote.origin.url'
  return url if url
  first = git('remote')?.split('\n')[0]
  if first then git 'remote', 'get-url', first else undefined

# `owner/repo` from a GitHub address, https or ssh. Undefined for any
# address that is not GitHub's.
parseGitHubRepo = (remoteUrl) ->
  return undefined unless remoteUrl
  found = remoteUrl.match /github\.com[\/:]([^\/]+)\/([^\/\.]+)/
  if found then "#{found[1]}/#{found[2]}" else undefined

# Scenario: A file outside the repository keeps its full path
# The file's path inside the checkout. A path that climbs out of the
# checkout is not recorded; this happens when the file is named through a
# symbolic link, because git reports the real folder.
relativeToRepo = (top, filePath) ->
  return undefined unless top and filePath
  relative = path.relative(top, filePath).replace /\\/g, '/'
  if relative.startsWith '..' then undefined else relative

# Rule: The first waypoint starts a flow and later ones join it

# The stages that store a waypoint. `ctx` starts as
#   { db, match, flowId, defaultLocalOnly, stepTitle, stepDesc }
# and gains `resultMatchId`, `stepContentId` and `flowMatchId` on the way.
saveMatch = (ctx, deps) ->
  runStages ctx, deps, [
    enrichWithGitInfo
    generateContentBasedId
    insertMatchRow
    insertStepContentRow
    ensureContainingFlow
    insertFlowMatchLink
  ]

# `repo_relative_file_path` may not be empty in the table, so a file outside
# any checkout stores its full path there.
enrichWithGitInfo = (ctx, deps) ->
  info = getGitInfo path.dirname(ctx.match.file_path), ctx.match.file_path, deps
  match = {
    ctx.match...
    git_repo_root: parseGitHubRepo(info.remoteUrl) or info.repoRoot
    git_commit_sha: info.commitSha
    git_branch: info.branch
    repo_relative_file_path: info.repoRelativePath ? ctx.match.file_path
  }
  { ctx..., match }

# The match's id is worked out from what it is: the same line of the same
# file at the same commit always gets the same id, on any machine. It is the
# first 32 hex characters of sha256("line|file_path|commit").
# Ref: https://nodejs.org/api/crypto.html#cryptocreatehashalgorithm-options
generateContentBasedId = (ctx) ->
  content = "#{ctx.match.line}|#{ctx.match.file_path}|#{ctx.match.git_commit_sha or 'unknown'}"
  id = crypto.createHash('sha256').update(content).digest('hex').slice 0, 32
  { ctx..., match: { ctx.match..., id } }

# Scenario: Capture the same line twice
# A second capture of the same line meets its own id. The row is kept and
# the fields that can fairly change are written again: the context, the
# line number, the path inside the repo.
# Ref: https://sqlite.org/lang_upsert.html
insertMatchRow = (ctx) ->
  match = ctx.match
  ctx.db.run """
    INSERT INTO matches
    (id, line, file_path, repo_relative_file_path, file_name, line_no,
     grep_meta, git_repo_root, git_commit_sha, git_branch)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
      grep_meta = excluded.grep_meta,
      line_no = excluded.line_no,
      repo_relative_file_path = excluded.repo_relative_file_path,
      file_name = excluded.file_name,
      updated_at = CURRENT_TIMESTAMP
  """, [
    match.id, match.line, match.file_path, match.repo_relative_file_path ? null, match.file_name
    match.line_no, match.grep_meta ? null, match.git_repo_root ? null
    match.git_commit_sha ? null, match.git_branch ? null
  ]
  { ctx..., resultMatchId: match.id }

# Scenario: Attach a title and a note
# A title or a note is a row of its own in `step_contents`.
# Ref: https://nodejs.org/api/crypto.html#cryptorandomuuidoptions
insertStepContentRow = (ctx) ->
  return ctx unless ctx.stepTitle or ctx.stepDesc
  id = crypto.randomUUID()
  ctx.db.run """
    INSERT INTO step_contents (id, kind, title, body, created_at, updated_at)
    VALUES (?, 'note', ?, ?, datetime('now'), datetime('now'))
  """, [id, ctx.stepTitle ? null, ctx.stepDesc ? null]
  { ctx..., stepContentId: id }

# Scenario: The first waypoint starts a flow
# Scenario: Keep a new flow local with --local-only
# With no --flow, a flow is made and named after the moment it was made.
ensureContainingFlow = (ctx, deps) ->
  return ctx if ctx.flowId
  flowId = insertFlow ctx.db,
    name: "New Flow #{deps.now().toISOString()}"
    description: 'Auto-created flow for match'
    git_repo_root: ctx.match.git_repo_root
    git_commit_sha: ctx.match.git_commit_sha
    git_branch: ctx.match.git_branch
    local_only: ctx.defaultLocalOnly ? no
  { ctx..., flowId }

insertFlow = (db, flow) ->
  id = crypto.randomUUID()
  db.run """
    INSERT INTO flows (
      id, name, description,
      git_repo_root, git_commit_sha, git_branch,
      local_only, created_at, updated_at, archived
    ) VALUES (?, ?, ?, ?, ?, ?, ?, datetime('now'), datetime('now'), 0)
  """, [
    id, flow.name, flow.description ? '', flow.git_repo_root ? null, flow.git_commit_sha ? null
    flow.git_branch ? null, (if flow.local_only then 1 else 0)
  ]
  id

# Scenario: Add to a flow with --flow
# The step goes on the end: its place is the number of steps the flow has,
# leaving out archived ones. A step with a title or a note is stored as a
# note that also points at its match, so both are drawn.
insertFlowMatchLink = (ctx) ->
  row = ctx.db.get 'SELECT COUNT(*) AS count FROM flow_matches WHERE flows_id = ? AND archived = 0', [ctx.flowId]
  flowMatchId = crypto.randomUUID()
  ctx.db.run """
    INSERT INTO flow_matches
    (id, flows_id, matches_id, order_index, content_kind, content_id, archived)
    VALUES (?, ?, ?, ?, ?, ?, 0)
  """, [
    flowMatchId, ctx.flowId, ctx.resultMatchId, row?.count ? 0
    (if ctx.stepContentId then 'note' else 'match'), ctx.stepContentId ? ctx.resultMatchId
  ]
  { ctx..., flowMatchId }

# Scenario: The saved line names the flow
# Other programs cut the flow id out of this line, so its shape is a promise:
#   Saved match <hash> → flow <uuid> (step <uuid>)
savedLine = (saved, input) ->
  line = "Saved match #{saved.resultMatchId} → flow #{saved.flowId} (step #{saved.flowMatchId})"
  line += " title=\"#{input.title}\"" if input.title
  line += " desc=\"#{input.desc.slice 0, 60}#{if input.desc.length > 60 then '…' else ''}\"" if input.desc
  line

# Feature: Export a flow
#
# `way export` prints a flow for other people or other programs. Markdown is
# the default. --json prints something else: the flow made flat for a
# renderer, with each step's code lines, focal line, link and parsed note
# already worked out. The scripts in scripts/render/coffee/ read that.

# Rule: A flow is named by its id or part of its name

# Scenario: No flow named
# Finding the flow is `resolveFlowId`, a helper shared with Show a flow.
# The arguments are checked before the database is opened.
exportFlow = (input, deps) ->
  throw new Error 'export: missing <flowId> argument' unless input.flow
  refuseJsonWithMarkdownFlags input
  refusePrettyWithOut input
  db = openDb deps
  aggregate = loadAggregate db, resolveFlowId db, input.flow
  if input.json then exportView aggregate, input, deps else exportMarkdown aggregate, input, deps

# Rule: Markdown is the default output

# Scenario: --pretty with --out
refusePrettyWithOut = (input) ->
  return unless input.pretty and input.out
  throw new Error 'export: --pretty cannot be combined with --out (ANSI escapes are not portable).'

# Scenario: Export Markdown with GitHub links
# Scenario: Leave links out with --no-export-links
# Scenario: Write to a file with --out
# Scenario: Render in the terminal with --pretty
# The Markdown itself is `generateFlowMarkdown`, a helper. For --pretty the
# heading links are dropped, as in `way show`.
# Ref: https://nodejs.org/api/fs.html#fswritefilesyncfile-data-options
exportMarkdown = (aggregate, input, deps) ->
  markdown = generateFlowMarkdown aggregate,
    export: input.exportLinks ? yes
    noInlineLinks: input.pretty ? no
  markdown = "#{addFrontmatter aggregate}\n#{markdown}" if input.frontmatter
  if input.out
    fs.writeFileSync path.resolve(deps.cwd, input.out), markdown
    return { stdout: "Wrote #{input.out}\n" }
  return showInTerminal markdown, deps if input.pretty
  { stdout: "#{markdown}\n" }

# Scenario: Add frontmatter with --frontmatter
# A few fields a person can read, then the whole flow as one line of JSON:
# the same data `way show --json` prints.
addFrontmatter = (aggregate) ->
  flow = aggregate.flow
  [
    '---'
    "id: #{JSON.stringify flow.id ? ''}"
    "name: #{JSON.stringify flow.name ? ''}"
    "local_only: #{flow.local_only ? false}"
    "created_at: #{JSON.stringify flow.created_at ? ''}"
    "updated_at: #{JSON.stringify flow.updated_at ? ''}"
    "flow: #{JSON.stringify aggregate}"
    '---'
  ].join '\n'

# Rule: --json prints a render-ready view

# Scenario: --json with a Markdown-only flag
refuseJsonWithMarkdownFlags = (input) ->
  return unless input.json and (input.pretty or input.frontmatter or input.exportLinks is no)
  throw new Error 'export: --json cannot be combined with --pretty, --frontmatter or ' +
    '--no-export-links (those shape the Markdown output).'

# Scenario: Export the view as JSON
# Scenario: Write the view with --out
exportView = (aggregate, input, deps) ->
  json = JSON.stringify toFlowView(aggregate), null, 2
  return { stdout: "#{json}\n" } unless input.out
  fs.writeFileSync path.resolve(deps.cwd, input.out), "#{json}\n"
  { stdout: "Wrote #{input.out}\n" }

# Flatten a flow into the view every renderer reads:
#   { name, description, descriptionSpans, repo, branch, commit, updatedAt,
#     files, steps: [ …toStepView… ] }
# Pure: plain data in, plain data out. Every field of the input may be
# missing, so a row from an older version fits as well as a new one.
toFlowView = (input) ->
  flow = input.flow ? {}
  steps = (toStepView step, index + 1 for step, index in input.matches ? [])
  files = []
  files.push step.file for step in steps when step.file and step.file not in files
  description = flow.description?.trim() ? ''
  {
    name: flow.name?.trim() or 'Untitled flow'
    description
    descriptionSpans: parseInline description
    repo: flow.git_repo_root ? null
    branch: flow.git_branch ? null
    commit: flow.git_commit_sha ? null
    updatedAt: flow.updated_at ? null
    files
    steps
  }

# Scenario: A note-only step has no code
# One step, flattened. Every key is always there, null when unknown, so a
# template language with no "if present" (Typst) can read it.
toStepView = (input, n) ->
  match = input.match
  title = input.step_content?.title?.trim()
  body = input.step_content?.body?.trim() ? ''
  base = { n, body, blocks: parseBlocks body }
  unless match and (match.repo_relative_file_path or match.file_path)
    return {
      base..., title: title or "Step #{n}", file: null, line: null, endLine: null, ref: null
      url: null, lang: 'text', lines: [], startLine: 1, hitIndex: -1
    }
  file = match.repo_relative_file_path or match.file_path
  line = Number(match.line_no) or 1
  context = readContext(match) ? { lines: [], startLine: line, hitIndex: -1, lang: 'text' }
  endLine = rangeEnd match, context
  isRange = endLine isnt null
  inBounds = 0 <= context.hitIndex < context.lines.length
  {
    base...
    title: title or "#{match.file_name or file}:#{line}"
    file, line, endLine
    ref: "#{file}:#{line}#{if endLine then "-#{endLine}" else ''}"
    url: stepUrl match, file, line, endLine
    lang: context.lang
    lines: context.lines
    startLine: context.startLine
    hitIndex: if isRange or not inBounds then -1 else context.hitIndex
  }

# Scenario: A range has an end line and no focal line
# A range capture stores its whole slice as the match's `line`. That is the
# one sure sign that tells it from a single line whose window starts on it.
rangeEnd = (match, context) ->
  isRange = context.lines.length > 1 and match.line is context.lines.join '\n'
  if isRange then context.startLine + context.lines.length - 1 else null

# A link that pins the commit, so it still points at these lines after the
# branch moves on. Only when the repository looks like GitHub's `owner/name`.
# Ref: https://docs.github.com/en/repositories/working-with-files/using-files/getting-permanent-links-to-files
stepUrl = (match, file, line, endLine) ->
  revision = match.git_commit_sha or match.git_branch
  isSlug = !!match.git_repo_root and /^[\w.-]+\/[\w.-]+$/.test match.git_repo_root
  return null unless isSlug and revision and match.repo_relative_file_path
  "https://github.com/#{match.git_repo_root}/blob/#{revision}/#{encodeURI file}" +
    "#L#{line}#{if endLine then "-L#{endLine}" else ''}"

# The stored context as an object. It is JSON in a text column; an object
# is taken as it is, and text that is not JSON counts as no context.
contextMeta = (stored) ->
  return stored if stored and typeof stored is 'object'
  return undefined unless typeof stored is 'string'
  try
    JSON.parse stored
  catch
    undefined

# Scenario: A step stored in the old context format
# The code lines of a step, whichever of three shapes they were stored in:
#   1. `context_lines`, as `way add` writes them now
#   2. `before` / `match` / `after` text, from older versions
#   3. nothing but the captured line itself
readContext = (match) ->
  lineNo = Number(match.line_no) or 1
  meta = contextMeta match.grep_meta
  lang = if typeof meta?.language is 'string' then meta.language else 'text'
  if Array.isArray meta?.context_lines
    lines = (String(text ? '').replace(/\r?\n$/, '') for text in meta.context_lines)
    startLine = Number(meta.context_start_line) or Math.max 1, lineNo - Math.floor lines.length / 2
    hit = meta.matched_index_in_context
    return { lines, startLine, hitIndex: (if typeof hit is 'number' then hit else lineNo - startLine), lang }
  if meta and (meta.before or meta.match or meta.after)
    before = splitLines meta.before
    lines = [before..., splitLines(meta.match)..., splitLines(meta.after)...]
    return { lines, startLine: Math.max(1, lineNo - before.length), hitIndex: before.length, lang }
  return { lines: match.line.split(/\r?\n/), startLine: lineNo, hitIndex: 0, lang } if match.line
  undefined

splitLines = (value) -> if value then String(value).replace(/\r?\n$/, '').split /\r?\n/ else []

# Scenario: A note is parsed into blocks
# A note is Markdown. Renderers that cannot draw Markdown get it as blocks:
#   { t: 'p', spans }   { t: 'ul' | 'ol', items }   { t: 'code', lang, v }
# Only the small part of Markdown that notes use is read.
# Ref: https://spec.commonmark.org/0.31.2/#blocks-and-inlines
parseBlocks = (body) ->
  blocks = []
  lines = body.split /\r?\n/
  paragraph = []
  flush = ->
    blocks.push { t: 'p', spans: parseInline paragraph.join ' ' } if paragraph.length
    paragraph = []
  index = 0
  while index < lines.length
    line = lines[index]
    fence = line.match /^\s*(`{3,})\s*(\S*)/
    item = line.match(/^\s*[-*+]\s+(.*)$/) ? line.match /^\s*\d+[.)]\s+(.*)$/
    if fence
      flush()
      index = fencedCode blocks, lines, index, fence
    else if item
      flush()
      listItem blocks, item[1], if /^\s*\d/.test line then 'ol' else 'ul'
    else if line.trim() then paragraph.push line.trim() else flush()
    index += 1
  flush()
  blocks

# Read a fenced block that opens at `lines[index]`. Returns the index of the
# line that closes it: a fence at least as long as the one that opened it.
fencedCode = (blocks, lines, index, fence) ->
  code = []
  index += 1
  while index < lines.length and not lines[index].trim().startsWith fence[1]
    code.push lines[index]
    index += 1
  blocks.push { t: 'code', lang: fence[2] or 'text', v: code.join '\n' }
  index

# Add a list item to the list before it, or start a new list.
listItem = (blocks, text, kind) ->
  previous = blocks[blocks.length - 1]
  if previous?.t is kind
    previous.items.push parseInline text
  else
    blocks.push { t: kind, items: [parseInline text] }
  return

# One of: `code`, **strong**, *em*, [text](href). Tried left to right at
# each place. `_em_` is left out on purpose: names like `order_index` in a
# note would turn italic.
INLINE = /`([^`]+)`|\*\*([^*]+)\*\*|\*([^*\s][^*]*)\*|\[([^\]]+)\]\(([^)\s]+)\)/g

# Scenario: An unsafe link becomes plain text
# Only http:, https:, mailto: and links with no scheme stay links.
isSafeHref = (href) -> /^(https?:|mailto:)/i.test(href) or not /^[a-z][a-z0-9+.-]*:/i.test href

# Split one line of a note into spans: { t: 'text' | 'code' | 'strong' |
# 'em' | 'link', v }, a link with `href` too. `v` is always plain text.
# Ref: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/String/matchAll
parseInline = (text) ->
  spans = []
  last = 0
  for found from text.matchAll INLINE
    spans.push { t: 'text', v: text.slice last, found.index } if found.index > last
    spans.push inlineSpan found
    last = found.index + found[0].length
  spans.push { t: 'text', v: text.slice last } if last < text.length
  spans

inlineSpan = (found) ->
  switch
    when found[1]? then { t: 'code', v: found[1] }
    when found[2]? then { t: 'strong', v: found[2] }
    when found[3]? then { t: 'em', v: found[3] }
    when isSafeHref found[5] then { t: 'link', v: found[4], href: found[5] }
    else { t: 'text', v: found[0] }

# Feature: List flows
#
# The plain list is a table for people. --plain and --json are for scripts:
# no header, no sentence. Archived flows are left out and archived steps are
# not counted.

# Rule: The default list is a table

listFlows = (input, deps) ->
  flows = getFlowsWithCounts openDb deps
  return { stdout: "#{JSON.stringify withIsoTimes(flows), null, 2}\n" } if input.json
  return { stdout: plainRows flows } if input.plain
  { stdout: flowsTable flows }

# Scenario: Archived flows are left out
# One row per flow, with its number of steps as `matchCount`. The order is
# by `updated_at` as it is stored, latest first.
# Ref: https://sqlite.org/lang_select.html#join
getFlowsWithCounts = (db) ->
  db.query """
    SELECT f.*, COUNT(fm.id) AS matchCount
    FROM flows f
    LEFT JOIN flow_matches fm ON f.id = fm.flows_id AND fm.archived = 0
    WHERE f.archived = 0
    GROUP BY f.id
    ORDER BY f.updated_at DESC
  """

# Scenario: List flows newest first
# Scenario: No flows yet
# The ID and NAME columns are as wide as their longest value.
flowsTable = (flows) ->
  return 'No flows yet. Try `way add <path>:<line>` to create one.\n' unless flows.length
  idWidth = Math.max 2, ((flow.id ? '').length for flow in flows)...
  nameWidth = Math.max 4, (flow.name.length for flow in flows)...
  row = (id, name, steps, updated) ->
    "#{id.padEnd idWidth}  #{name.padEnd nameWidth}  #{steps.padEnd 5}  #{updated}"
  header = row 'ID', 'NAME', 'STEPS', 'UPDATED'
  lines = [header, '-'.repeat header.length]
  for flow in flows
    lines.push row flow.id ? '', flow.name, String(flow.matchCount), toIso8601 flow.updated_at
  lines.join('\n') + '\n'

# Rule: --plain and --json are for scripts

# Scenario: List as tab-separated lines
# Scenario: No flows prints nothing with --plain
# No header, so `cut -f2` and `wc -l` work on every line the same.
plainRows = (flows) ->
  rows = for flow in flows
    "#{flow.id ? ''}\t#{flow.name}\t#{flow.matchCount}\t#{toIso8601 flow.updated_at}\n"
  rows.join ''

# Scenario: List as JSON
# Scenario: No flows is an empty array
withIsoTimes = (flows) ->
  for flow in flows
    { flow..., created_at: toIso8601(flow.created_at), updated_at: toIso8601(flow.updated_at) }

# Rule: Timestamps read the same however they were stored

# Scenario: A SQLite timestamp is read as UTC
# Scenario: A timestamp that cannot be read is shown as stored
# SQLite writes "2026-06-30 11:56:25", in UTC but with nothing to say so;
# rows synced from the extension hold "2026-04-07T13:33:26.423Z". Read as it
# stands, the first would be taken for local time, so it is made explicit
# before it is parsed.
# Ref: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Date/Date#date_time_string_format
toIso8601 = (stamp) ->
  return '' unless stamp
  candidate = if stamp.includes 'T' then stamp else stamp.replace(' ', 'T') + 'Z'
  parsed = new Date candidate
  if Number.isNaN parsed.getTime() then stamp else parsed.toISOString()

# Feature: Rename a flow
#
# A flow made by `way add` is named after the moment it was made. Renaming
# gives it a name it can be found by. The id must be the flow's whole id:
# unlike show and export, a part of the name is not looked for.

# Scenario: No id given
# Scenario: No new name given
# Scenario: A name of several words needs no quotes
# The edge joins every word after the id with single spaces.
renameFlow = (input, deps) ->
  throw new Error 'rename: missing <flowId> argument' unless input.id
  throw new Error 'rename: missing <newTitle> argument' unless input.name
  storeFlowName openDb(deps), input.id, input.name
  { stdout: "Renamed flow #{input.id} → \"#{input.name}\"\n" }

# Scenario: Rename a flow
# Scenario: No flow has that id
# The flow is looked for first: an UPDATE that matches nothing is not an
# error to SQLite, and the user would be left wondering. The time of the
# change is stored, which moves the flow to the top of `way list`.
storeFlowName = (db, id, name) ->
  flow = db.get 'SELECT id FROM flows WHERE id = ? AND archived = 0', [id]
  throw new Error "Flow not found: #{id}" unless flow
  db.run "UPDATE flows SET name = ?, updated_at = datetime('now') WHERE id = ?", [name, id]
  return

# Feature: Render a flow to other formats
#
# Done by separate programs, the scripts in scripts/render/coffee/. They are
# not `way` commands and never load this file or open the database: each
# one runs `way export <flow> --json` and lays out the view that prints
# (`toFlowView`, under Export a flow). The work of this story that is in
# this file is that view.

# Rule: Every renderer reads the exported view
#
# scripts/render/coffee/_flow.coffee: `readArgs` reads a script's command
# line, `loadFlow` fetches the view from `way` (or from stdin, for `-`) and
# refuses anything that is not the view, and `emit` writes the result.
# scripts/render/coffee/render.coffee runs one format or all of them.

# Rule: HTML is one self-contained page
#
# scripts/render/coffee/html.coffee, `renderHtml`.

# Rule: Marp is one slide per step
#
# scripts/render/coffee/marp.coffee, `renderMarp`.

# Rule: Typst sets a PDF
#
# scripts/render/coffee/typst.coffee, `compilePdf`, with the templates in
# scripts/render/templates/.

# Rule: Mermaid and CodeTour are plain text
#
# scripts/render/coffee/mermaid.coffee, `renderMermaid`, and
# scripts/render/coffee/codetour.coffee, `renderCodeTour`.

# Feature: Set up the database
#
# `way init` makes the folder and the file, lays down the tables, and brings
# an older database up to date. It is safe to run at any time: a database
# that is already there is copied to a backup first.
#
# The stages run in the order `setUpDatabase` lists them. They are grouped
# below by the Rule they serve, which is not quite that order: the check for
# sqlite3 runs after the backup, and before anything is opened.

setUpDatabase = (input, deps) ->
  ctx = runStages {}, deps, [
    resolvePaths
    ensureStorageDir
    createTimestampedBackup
    cleanupOldBackups
    ensureSqlite3Available
    openAndApplySchema
    ensureLocalOnlyColumn
    ensureSyncedAtColumn
    cleanupOrphanedFlowMatches
  ]
  { stdout: "Initialised at #{ctx.dbPath}\n" }

# Rule: The database lives in the home folder unless --db says otherwise

# Scenario: Set up in the home folder
# Scenario: Set up at a path given with --db
# Scenario: No home folder and no --db
resolvePaths = (ctx, deps) ->
  home = deps.env.HOME ? deps.env.USERPROFILE
  if not home and not deps.dbPath
    throw new Error 'Cannot resolve database path: $HOME is unset and no dbPath given.'
  storageDir = if home then path.join home, '.waystation' else deps.cwd
  { ctx..., storageDir, dbPath: deps.dbPath ? path.join storageDir, 'way.db' }

# The folder under HOME is made even when --db points somewhere else. Old
# backups are looked for in it (see `cleanupOldBackups`).
# Ref: https://nodejs.org/api/fs.html#fsmkdirsyncpath-options
ensureStorageDir = (ctx) ->
  fs.mkdirSync ctx.storageDir, { recursive: yes }
  ctx

# Rule: Setting up again is safe

# How many backups to keep.
MAX_BACKUPS_TO_RETAIN = 10

# Scenario: Set up twice keeps a backup
# The copy sits beside the database: way.db → way-backup-<milliseconds>.db.
# Ref: https://nodejs.org/api/fs.html#fscopyfilesyncsrc-dest-mode
createTimestampedBackup = (ctx, deps) ->
  return { ctx..., backupPath: null } unless fs.existsSync ctx.dbPath
  backupPath = ctx.dbPath.replace /\.db$/, "-backup-#{deps.now().getTime()}.db"
  fs.copyFileSync ctx.dbPath, backupPath
  deps.log.log "[init] Backup created: #{backupPath}"
  { ctx..., backupPath }

# Scenario: Only the ten newest backups are kept
# The number in a backup's name is when it was made, so the largest are the
# newest. A failure here never stops the set-up.
cleanupOldBackups = (ctx, deps) ->
  try
    backups = []
    for name in fs.readdirSync ctx.storageDir
      found = /-backup-(\d+)\.db$/.exec name
      backups.push { name, time: parseInt found[1], 10 } if found
    backups.sort (a, b) -> b.time - a.time
    removeBackup ctx.storageDir, backup.name, deps for backup in backups[MAX_BACKUPS_TO_RETAIN..]
  catch err
    deps.log.warn "[init] Backup cleanup skipped: #{err}"
  ctx

removeBackup = (storageDir, name, deps) ->
  try
    fs.rmSync path.join storageDir, name
    deps.log.log "[init] Deleted old backup: #{name}"
  catch err
    deps.log.warn "[init] Failed to delete backup #{name}: #{err}"
  return

# Scenario: An older database gains the new columns
# `CREATE TABLE IF NOT EXISTS` leaves a table that is already there alone,
# so a column added to the schema later is added here, once.
# Ref: https://sqlite.org/pragma.html#pragma_table_info
addFlowsColumnIfMissing = (ctx, deps, column, definition) ->
  rows = ctx.db.query "SELECT COUNT(*) AS count FROM pragma_table_info('flows') WHERE name='#{column}'"
  if rows[0]?.count is 0
    deps.log.log "[init] Adding #{column} column to flows"
    ctx.db.run "ALTER TABLE flows ADD COLUMN #{column} #{definition}"
  ctx

ensureLocalOnlyColumn = (ctx, deps) -> addFlowsColumnIfMissing ctx, deps, 'local_only', 'BOOLEAN DEFAULT FALSE'

ensureSyncedAtColumn = (ctx, deps) -> addFlowsColumnIfMissing ctx, deps, 'synced_at', 'DATETIME'

# Scenario: Steps whose code is gone are removed
# Two machines that captured the same line used to make two matches. Sync
# kept one, and the other machine's step was left pointing at nothing.
cleanupOrphanedFlowMatches = (ctx) ->
  ctx.db.run """
    DELETE FROM flow_matches
    WHERE matches_id IS NOT NULL
      AND matches_id NOT IN (SELECT id FROM matches)
  """
  ctx

# Rule: sqlite3 must be installed

# Scenario: sqlite3 is not installed
ensureSqlite3Available = (ctx, deps) ->
  installed = deps.checkSqlite()
  unless installed.available
    throw new Error 'sqlite3 CLI not found on PATH. Install it (macOS: `brew install sqlite`, ' +
      'Ubuntu/Debian: `sudo apt install sqlite3`, Fedora: `sudo dnf install sqlite`, ' +
      'Arch: `sudo pacman -S sqlite`, Windows: https://sqlite.org/download.html) and re-run.'
  { ctx..., sqliteVersion: installed.version }

# Scenario: Narrate the steps with -v
# `deps.log` is silent unless -v was given; the driver and the stages above
# all speak through it.
openAndApplySchema = (ctx, deps) ->
  db = deps.open ctx.dbPath, deps.log
  db.applySchema deps.schemaPath
  { ctx..., db }

# Feature: Show a flow
#
# `way show` re-walks a saved route: the flow as Markdown, drawn in the
# terminal. --json and --raw give the same flow to scripts.

# Rule: A flow is named by its id or part of its name

# Scenario: No flow named
# Finding the flow is `resolveFlowId`, a helper: Export a flow finds flows
# the same way.
showFlow = (input, deps) ->
  throw new Error 'show: missing <flowId> argument' unless input.flow
  db = openDb deps
  aggregate = loadAggregate db, resolveFlowId db, input.flow
  return { stdout: "#{JSON.stringify aggregate, null, 2}\n" } if input.json
  return { stdout: rawSummary aggregate } if input.raw
  showInTerminal generateFlowMarkdown(aggregate, { export: no, noInlineLinks: yes }), deps

# Rule: The default view is Markdown through the best renderer installed
#
# Both halves are helpers, because `way export --pretty` uses them too:
# `generateFlowMarkdown` writes the Markdown, with no links in the headings,
# and `showInTerminal` tries glow, then bat, then the built-in renderer, and
# last prints the Markdown as it is.

# Rule: --json and --raw are for scripts

# Scenario: Print a field summary with --raw
# A step with a title or a note is stored as a note that also points at its
# code, so it is listed as "[note]" and its title, not as its file.
rawSummary = (aggregate) ->
  lines = ["# #{jpGet aggregate, P.flowName}", "  id: #{jpGet aggregate, P.flowId}"]
  description = jpGet aggregate, P.flowDescription
  lines.push "  description: #{description}" if description
  lines.push "  updated_at: #{jpGet aggregate, P.flowUpdatedAt}", ''
  steps = jpGet(aggregate, P.matches) ? []
  lines.push "Steps (#{steps.length}):"
  for step, index in steps
    kind = jpGet aggregate, P.matchKind index
    what = if kind is 'match'
      "#{jpGet aggregate, P.matchFilePath index}:#{jpGet aggregate, P.matchLineNo index}"
    else
      jpGet(aggregate, P.stepTitle index) or '(untitled)'
    lines.push "  #{index + 1}. [#{kind}] #{what}"
  lines.join('\n') + '\n'

# Feature: Sync flows
#
# Sync is not built. The command only says so, and exits with status 2 so a
# script can tell "not built" from a real failure. It never opens the
# database.

# Scenario: Sync is not built yet
syncFlows = ->
  stderr: 'sync is not yet implemented. Pushing and pulling flows lands in a follow-up.\n'
  code: 2

# Feature: Use way from the terminal
#
# Done wholly at the edge: src/cli.coffee. There, `main` reads the command
# line against `OPTIONS`, prints `USAGE` or the version, hands anything else
# to `dispatch`, and `emit` writes the story's result and sets the exit
# status. A story that throws is printed by `fail` as one "Error:" line.

# One export opens every section to tests. tests/big_shape.test.coffee fails
# if a function above is missing from it.
module.exports = {
  addWaypoint, parseAddSpec, readSourceFile, buildMatchFromCapture, detectLanguage
  probe, getGitInfo, findBranch, findRemoteUrl, parseGitHubRepo, relativeToRepo
  saveMatch, enrichWithGitInfo, generateContentBasedId, insertMatchRow, insertStepContentRow
  ensureContainingFlow, insertFlow, insertFlowMatchLink, savedLine
  exportFlow, refusePrettyWithOut, exportMarkdown, addFrontmatter, refuseJsonWithMarkdownFlags, exportView
  toFlowView, toStepView, rangeEnd, stepUrl, contextMeta, readContext, splitLines
  parseBlocks, fencedCode, listItem, isSafeHref, parseInline, inlineSpan
  listFlows, getFlowsWithCounts, flowsTable, plainRows, withIsoTimes, toIso8601
  renameFlow, storeFlowName
  setUpDatabase, resolvePaths, ensureStorageDir, createTimestampedBackup, cleanupOldBackups
  removeBackup, addFlowsColumnIfMissing, ensureLocalOnlyColumn, ensureSyncedAtColumn
  cleanupOrphanedFlowMatches, ensureSqlite3Available, openAndApplySchema
  showFlow, rawSummary
  syncFlows
}

# ── REPL examples ────────────────────────────────────────────────────────
# From the repo root, start `npx coffee`, then paste:
#
# way = require './src/big'
# Object.keys way                      # every function in every section
