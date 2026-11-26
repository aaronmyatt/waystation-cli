# waystation-cli

> Capture the route you took through a codebase, replay it later.

`way` is a command-line tool for building **flows**: ordered `file:line` stops through a codebase,
each with a title and a note on why it matters. Flows live in a local SQLite database, render to
Markdown, and open in the Waystation VS Code extension.

It is written in CoffeeScript and runs on Node.

---

## Why it exists

When you're tracing a bug, learning an unfamiliar codebase, or preparing to hand off work, the
_path_ you walked through the code is often more valuable than any single file you ended on. A
waystation is the saved form of that path: a sequence of `file:line` captures, interleaved with your
own notes, that can later be rendered to Markdown (for a PR, a doc, or an LLM prompt) or re-opened
inside the VS Code extension.

---

## Status

Pre-1.0 (`v0.0.1`). `way sync` is not built yet.

---

## Requirements

- [Node.js](https://nodejs.org) 26 or newer.
- The `sqlite3` program on `$PATH` (`sqlite3 --version`). `way` drives it as a child process, so
  there is nothing to compile.
- `git`, for recording where a captured line lives. `gh` is used too when it is installed.

Optional, for `way show` and `way export --pretty`:
[`glow`](https://github.com/charmbracelet/glow) or [`bat`](https://github.com/sharkdp/bat). Without
either, a built-in renderer is used.

---

## Install

```sh
git clone https://github.com/aaronmyatt/waystation-cli.git
cd waystation-cli
npm ci
ln -sf "$PWD/bin/way" ~/.local/bin/way    # any folder on your PATH
way init
```

`bin/way` runs the CoffeeScript source as it is; there is no build step.

---

## Usage

The database is `$HOME/.waystation/way.db`. `--db <path>` uses another one.

```text
way <command> [options]

COMMANDS
  init                                Initialise the local SQLite database.
  list   [--json] [--plain]           Print all flows.
  show   <flowId>                     Render the flow via glow/bat/marked-terminal.
         [--raw] [--json]               --raw: structured fields; --json: aggregate JSON.
  export <flowId> [--out FILE]        Render a flow as Markdown to stdout/file.
         [--frontmatter]                Include YAML+JSON frontmatter block.
         [--no-export-links]            Suppress GitHub permalinks.
         [--pretty]                     Pipe through glow/bat/marked-terminal (no --out).
         [--json]                       Render-ready JSON instead of Markdown: steps
                                        flattened, code context unpacked, notes parsed.
  add    <path>:<line>[:<endLine>]    Capture a line as a new step.
         [--flow ID] [--local-only]
         [--title STR] [--desc STR]     Attach a heading & description.
  rename <flowId> <newTitle>          Give a flow a meaningful name.
  sync                                (not yet implemented)

GLOBAL OPTIONS
  --db   <path>     Use a non-default database file.
  -v, --verbose     Echo internal log lines.
  -V, --version     Print version and exit.
  -h, --help        Show this help.
```

### A typical session

```sh
way init                                           # once

# The first `add` starts a flow and prints its id.
way add src/server.ts:42 --title "Entry point" --desc "why: every request lands here"
#   Saved match 3c1f… → flow 0a2ce11b-… (step 9d41…) title="Entry point" desc="why: …"

way add src/cache.ts:88:104 --flow 0a2ce11b-…      # a range, added to that flow
way rename 0a2ce11b-… cache-ttl-unit-mismatch      # a name to find it by

way list                                           # every flow, newest first
way show cache-ttl                                 # by id, or any part of the name
way export cache-ttl --out flow.md                 # Markdown with GitHub links
way export cache-ttl --json | coffee scripts/render/coffee/html.coffee - -o flow.html
```

- `add` records the commit, branch and GitHub repository of each line, and gives the same line at
  the same commit the same id every time.
- `--flow` takes a flow's id. `show` and `export` also take part of a name; `rename` needs the id.
- `--local-only` on the first `add` marks the new flow as one that must never be synced.
- An option `way` does not know, or a text option with no value after it, is an error.

### Other formats

The scripts in `scripts/render/coffee/` read `way export <flow> --json` and write a self-contained
HTML page, a Marp slide deck, a Typst PDF, a Mermaid diagram, or a VS Code CodeTour. Each takes a
flow's id or name, or `-` to read the JSON from stdin, and `-o <file>`. `render.coffee all <flow>`
writes every format into `dist/render/`. They need the `coffee` command
(`npm install -g coffeescript`, or run them with `npx coffee` from this folder).

---

## How the code is laid out

One big file, after [bigolfile](https://github.com/aaronmyatt/bigolfile): the stories are Gherkin
feature files, and the code is one file that tells those stories in order.

```text
capabilities/<slug>/<slug>.feature   the stories; folder order is story order
src/big.coffee                       every story's code, under "# Feature:", "# Rule:"
                                     and "# Scenario:" comments that match the stories
src/big_helpers.coffee               code two or more stories call
src/cli.coffee, bin/way              the command line: argv in, one story called, result out
src/sqlite.coffee                    the one file that drives the sqlite3 program
schema.sql                           the tables
scripts/entry.coffee                 the finder: a story's name → its lines in the big file
scripts/render/coffee/               the renderers
tests/                               one test per scenario, named after it
tests/golden/                        a session recorded from the Deno build this was ported from
```

To find the code for anything a feature file says, search `src/big.coffee` for the scenario's name,
or ask the finder:

```sh
npm run entry -- "Capture a range"
#   src/big.coffee:115-159  Scenario: Capture a range
#     buildMatchFromCapture  src/big.coffee:124

npm run entry -- --debug "Capture a range"     # a debugger command for that scenario's test
```

### Data model

Four tables carry a flow (see [`schema.sql`](./schema.sql)):

| Table           | Role                                                                                        |
| --------------- | ------------------------------------------------------------------------------------------- |
| `flows`         | A named route. Carries git context, `local_only` and `synced_at`.                           |
| `matches`       | One code location, unique by `(line, file_path, git_commit_sha)`.                           |
| `flow_matches`  | The ordered steps of a flow. `content_kind` says whether a step is a match or a note.       |
| `step_contents` | A step's title and note.                                                                    |

`tags`, `flow_tags`, `flow_history` and `user_favourite_tags` exist for features that are not built
yet. The VS Code extension and the Waystation backend read the same file, so column names are a
contract.

---

## Development

```sh
npm test              # everything: scenario tests, sync check, shape check, goldens
npm run check         # only the sync check between the feature files and the big file
npm run check:watch   # the same, again on every save
npm run golden        # replay the recorded session against bin/way
npm run entry -- "…"  # the finder
npm run lint          # coffeelint
```

- The **sync check** fails when a heading in the big file names a Feature, Rule or Scenario that no
  feature file has, when a story has no section, or when sections are out of order.
- Each **scenario** runs as a test of the same name:
  `npm test -- --test-name-pattern='^Add a waypoint Capture a range$'`.
- [`CLAUDE.md`](./CLAUDE.md) has the rules for where new code goes.

---

## References

- CoffeeScript 2: <https://coffeescript.org/>
- Node.js test runner: <https://nodejs.org/api/test.html>
- `util.parseArgs`: <https://nodejs.org/api/util.html#utilparseargsconfig>
- `sqlite3` program: <https://sqlite.org/cli.html>
- Gherkin: <https://cucumber.io/docs/gherkin/reference/>
- JSON Pointer (RFC 6901): <https://datatracker.ietf.org/doc/html/rfc6901>
- `marked-terminal`: <https://github.com/mikaelbr/marked-terminal>

---

## License

MIT.
