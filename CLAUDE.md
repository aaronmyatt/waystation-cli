# Project: waystation-cli

Overarching implementation philosophy: https://wiki.c2.com/?MakeItWorkMakeItRightMakeItFast

A CLI, `way`, for capturing and replaying routes through a codebase ("flows"). CoffeeScript 2 on
Node, SQLite through the `sqlite3` program. Laid out as one big file, the
[bigolfile](https://github.com/aaronmyatt/bigolfile) way: the stories are Gherkin feature files, and
the code is one file that tells those stories in order.

---

## Layout

| What                 | Where                                | Notes                                                                                      |
| -------------------- | ------------------------------------ | ------------------------------------------------------------------------------------------ |
| The stories          | `capabilities/<slug>/<slug>.feature` | Strict Gherkin. Folder order is story order. No pointers to code in them.                  |
| The big file         | `src/big.coffee`                     | Every story's code, in story order, under `# Feature:` / `# Rule:` / `# Scenario:` comments |
| Helpers              | `src/big_helpers.coffee`             | Code two or more stories call. No story headings.                                          |
| The edge             | `src/cli.coffee`, `bin/way`          | Reads argv, calls one story, prints its result, sets the exit status. No rules about flows. |
| SQLite               | `src/sqlite.coffee`                  | Third-party integration: one `sqlite3` process per statement, SQL on stdin, `-json` out.   |
| Data model           | `schema.sql`                         | The VS Code extension and the backend read the same tables. Do not rename columns.         |
| Renderers            | `scripts/render/coffee/*.coffee`     | Separate programs that read `way export <flow> --json`.                                    |
| The finder           | `scripts/entry.coffee`               | `npm run entry -- "<Feature, Rule or Scenario name>"`                                      |
| Tests                | `tests/*.test.coffee`                | `node:test`. One test per scenario, named after it.                                        |
| Recorded behaviour   | `tests/golden/`                      | A session recorded from the Deno build this was ported from. `npm run golden` replays it.  |

---

## Where code goes

- **New behaviour starts as a scenario.** Add it to the story's feature file (tag it `@todo` until
  it is built), then write its code in that story's section of `src/big.coffee`, and its test in
  `tests/big.test.coffee` under the same name. No new file is made for it.
- **Code only one story calls lives in that story's section.** Code two or more stories call moves
  to `src/big_helpers.coffee`. Tests never make code shared. Code nothing calls is deleted.
- **A story is plain functions: `(input, deps) -> { stdout, stderr, code }`.** `deps` is the outside
  world as plain values (`src/cli.coffee`, `liveDeps`): `openDb` via `deps.open`, `deps.run` for
  child processes, `deps.env`, `deps.cwd`, `deps.log`, `deps.now`. Stories never print, exit, or
  read `process.*`. A test passes its own `deps` (`tests/support/world.coffee`).
- **A multi-step story lists its stages where it is called**: `runStages ctx, deps, [a, b, c]`.
  Every stage takes `(ctx, deps)` and returns the context.
- **Only four kinds of code may live outside the big file without a reason of their own**: the data
  model, the edge, the dispatcher, a third-party integration. Anything else needs its reason
  written in the big file's header.

## Finding code

```sh
npm run entry -- "Capture a range"                  # src/big.coffee:first-last, and its functions
npm run entry -- "Show a flow > No flow matches"    # when two stories share a name
npm run entry -- --debug "Capture a range"          # a `node inspect` command with breakpoints
```

Read the slice the finder prints, plus the helpers it calls. Load the whole big file only when you
need to.

## Checks

```sh
npm test              # everything below
npm run check         # sync check only: feature files vs the big file's headings
npm run check:watch   # the same, again on every save
npm run golden        # replay the recorded session against bin/way
npm run lint          # coffeelint
```

- **Sync check** (`tests/big_file.test.coffee`): every heading names a real Feature, Rule or
  Scenario; every Feature has a section; sections follow folder order; a section has every Rule in
  order; helpers stay under half the size of the big file.
- **Shape check** (`tests/big_shape.test.coffee`): functions are 60 lines or fewer; no function
  assigns to a top-level name; every function in the big file is on its export.
- **Scenario tests** are registered with `scenarios 'Feature name', { 'Scenario name': -> … }`. A
  key that names no scenario fails. A scenario with no test fails. `@todo` scenarios are todos.
- **Goldens**: if you change what `way` prints or stores on purpose, record again with
  `GOLDEN_RECORD=1 npm run golden` and read the diff of `tests/golden/` before committing it. That
  diff is the change in behaviour; say so in the commit.

---

## CoffeeScript rules for this project

These each bit during the port. The shape check catches the second; the rest are on you.

- **Top-level functions are written `name = (args) ->` on one line.** The finder reads the file
  line by line.
- **Never assign, inside a function, to a name that exists at the top level.** CoffeeScript has no
  `var`: `probe = …` inside a function overwrites a top-level `probe`. Keep Node built-ins as
  namespaces (`fs.`, `path.`, `crypto.`) and pick local names that are not function names.
- **A function returns its last line.** A stage that ends in a loop or a write returns that, not
  the context. End it with `ctx`, or `return` when nothing is meant.
- **Functions are not hoisted.** A name is only defined once its line has run. Calling a function
  defined further down is fine from inside another function; using it at load time is not.
- **`for x in list` is for arrays; `for x from iterator` for anything else** (`matchAll`, Maps).
- **Multi-line SQL goes in `"""` heredocs.** A plain `"…"` string joins its lines, so a `--` comment
  would swallow the rest of the query.
- **`a ? b` is JavaScript's `a ?? b`; `a or b` is `a || b`.** They differ for `0`, `''` and `false`.
- **Synchronous throughout** (`spawnSync`, `fs.*Sync`). There is no checker for a forgotten `await`.
- **Never call `process.exit` after printing.** Set `process.exitCode`; an early exit cuts piped
  output short.

## Comment style

- Every file opens with a header saying what it is for; every file ends with a
  `# ── REPL examples ──` block of pasteable snippets.
- Wherever a library, platform API or external program is used, a comment gives the URL of its
  official docs.
- Comments say why, in short plain sentences. `# ── Section ──` rules break up long files.

## SQLite patterns

- No ORM. Raw SQL with positional `?` parameters: `db.query` for rows, `db.get` for the first row,
  `db.run` for writes.
- `sqlite3` has no way to pass parameters, so `bindParameters` in `src/sqlite.coffee` quotes them.
  Never build SQL from user text any other way.
- `INSERT … ON CONFLICT DO UPDATE` for writes that may repeat.
- A match's id is worked out from what it is (sha256 of `line|file_path|commit`, 32 hex
  characters), so the same capture is the same row on every machine.
- A schema change is made in `schema.sql`, plus a guarded `ALTER TABLE` stage in the "Set up the
  database" story for databases that already exist. `waystation-vscode/schema.sql` is a copy; it
  must change with it.

---

## Ticket shaping — never land a breakage that "the next ticket fixes"

Every ticket should be **shippable on its own** without breaking the running CLI. If the only thing
keeping the tool working after this ticket lands is a future ticket whose code isn't written yet,
the boundary is in the wrong place.

The principle:

- **A new DB column or constraint is a contract with two sides.** A ticket that adds one must also
  include — or be paired with — the writes that satisfy it. If they can't fit in one ticket, the
  schema ticket should land the column as nullable and the follow-up ticket should add the
  constraint after the writes are in place.
- **"It'll be fixed by the next ticket" is not a defence.** Mid-branch breakage blocks every other
  parallel workstream that needs to verify against a running tool.
- **Look for the same shape in:** new required CLI args, new exported types that callers must now
  provide, new pipeline stages that previous stages don't populate.

---

## Decompose to small, deployable steps that accrete to the public interface

When a feature is large, **split it into the smallest steps that each ship green** and order them so
capability _accretes_ toward the public interface. More small tickets beat fewer big ones.

Principles:

- **Step 1 is a pure refactor — behaviour-identical.** Extract a primitive, route existing callers
  through it with zero behaviour change. Now every later step has one place to add capability.
- **One primitive, many accreting steps.** New features add to the _same_ pipeline, never forked. An
  explicit AC forbids a second copy.
- **The interface flip is the LAST functional change, and it's dependency-gated.** Turning on the
  user-visible behaviour happens after its safety prerequisites close.
- **Find the steps with no dependencies — they're "ready now" roots.** A good decomposition has more
  than one entry point.
- **Transitional states are a feature, not a smell.** A nullable column that becomes required later,
  or a no-op pipeline stage that gets wired in later — land the permissive version first, tighten
  once its dependencies are in place.

When _not_ to over-split: a genuinely atomic change (one function, one test) doesn't need a chain.

---

## Scope discipline — Make It Work first

- **Don't pull future-phase concerns into the current phase.** Hardcoded constants are fine _when
  there's a known follow-up phase to make them configurable_.
- **Verify the current AC before reaching for the next task.**
- **Trust the phase plan to constrain you.** If you're tempted to refactor something the current
  task doesn't name, capture it as a Draft and move on.

---
