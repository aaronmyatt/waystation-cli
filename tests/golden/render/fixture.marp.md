---
marp: true
theme: default
size: 16:9
paginate: true
title: "How way export renders a flow"
footer: "How way export renders a flow"
style: |
  section {
    --bg: #faf9f6; --ink: #1c1b19; --muted: #6b675f; --line: #e2ded5;
    --accent: #0f766e; --accent-soft: rgba(15,118,110,.11); --code-bg: #f3f1eb;
    --c: #8a857a; --s: #a1420f; --n: #955a00; --k: #6b3fd4; --f: #1f55c9; --t: #0f766e;
    --sans: ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
    --mono: ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, "Liberation Mono", monospace;
    width: 1280px; height: 720px;
    padding: 62px 64px 52px;
    align-content: start;
    background: var(--bg); color: var(--ink);
    font: 22px/1.45 var(--sans);
  }
  section a { color: var(--accent); }
  section h1, section h2 { margin: 0; padding: 0; border: 0; color: var(--ink); }
  section h2 { font-size: 34px; line-height: 44px; letter-spacing: -.005em; }
  section > p, section > ul, section > ol { margin: 14px 0 0; max-width: 1000px; }
  section li { margin: .2em 0; }
  section :not(pre) > code {
    padding: .12em .38em; border-radius: 4px;
    background: var(--code-bg); color: inherit; font: .86em var(--mono);
  }

  /* Step number badge + "3 / 9", both from Marp's page number. */
  section[data-marpit-pagination] h2 { padding-left: 60px; }
  section[data-marpit-pagination]::after {
    content: attr(data-marpit-pagination);
    position: absolute; left: 64px; top: 62px; right: auto; bottom: auto;
    width: 44px; height: 44px; padding: 0; border-radius: 50%;
    background: var(--accent); color: #fff;
    font: 650 20px/44px var(--sans); text-align: center;
    font-variant-numeric: tabular-nums;
  }
  section[data-marpit-pagination]::before {
    content: attr(data-marpit-pagination) " / " attr(data-marpit-pagination-total);
    position: absolute; right: 64px; bottom: 20px;
    font: 14px/1.4 var(--sans); color: var(--muted); font-variant-numeric: tabular-nums;
  }

  /* Breadcrumb (file:line) above the title; flow name below the content. */
  section header, section footer {
    left: 64px; right: auto; margin: 0; color: var(--muted);
  }
  section header { top: 26px; font: 15px/1.4 var(--mono); }
  section footer { bottom: 20px; font: 14px/1.4 var(--sans); }
  section header a { color: inherit; text-decoration: none; }
  section header code { padding: 0; background: none; font: inherit; }

  /* Code blocks. The per-slide style sets --gutter, --ln and --hit on the step's panel. */
  section pre {
    margin: 16px 0 0; padding: 14px 0; overflow: hidden;
    border: 1px solid var(--line); border-radius: 10px;
    background: var(--code-bg); font: 16px/24px var(--mono); tab-size: 2;
  }
  section > pre > code { min-width: 1150px; }
  section pre > code {
    display: block; position: relative; box-sizing: border-box;
    padding: 0 20px 0 var(--gutter, 20px); color: var(--ink); font: inherit;
    background-color: transparent;
    background-image:
      linear-gradient(var(--accent), var(--accent)),
      linear-gradient(var(--accent-soft), var(--accent-soft));
    background-repeat: no-repeat;
    background-size: 3px 24px, 100% 24px;
    background-position: 0 calc(var(--hit, -1) * 24px);
  }
  section pre > code::before {
    content: var(--ln, "");
    position: absolute; left: 0; top: 0; width: 3.6em;
    text-align: right; white-space: pre; color: var(--muted); opacity: .65;
  }
  section pre code [class^="hljs-"] { color: inherit; font-style: normal; font-weight: inherit; }
  section pre code .hljs-comment, section pre code .hljs-quote { color: var(--c); font-style: italic; }
  section pre code .hljs-string, section pre code .hljs-regexp { color: var(--s); }
  section pre code .hljs-number, section pre code .hljs-literal { color: var(--n); }
  section pre code .hljs-keyword, section pre code .hljs-doctag { color: var(--k); }
  section pre code .hljs-title, section pre code .hljs-section { color: var(--f); }
  section pre code .hljs-type, section pre code .hljs-built_in { color: var(--t); }

  /* Title slide. */
  section.lead { align-content: center; }
  section.lead > p:first-of-type {
    margin: 0 0 14px; color: var(--accent);
    font-size: 15px; font-weight: 600; letter-spacing: .14em; text-transform: uppercase;
  }
  section.lead h1 { font-size: 58px; line-height: 1.12; letter-spacing: -.015em; }
  section.lead h1 + p { margin-top: 20px; max-width: 900px; color: var(--muted); font-size: 26px; }
  section.lead > p:last-of-type { margin-top: 30px; color: var(--muted); font-size: 16px; }
  section.lead > p:last-of-type code {
    padding: 4px 12px; border: 1px solid var(--line); border-radius: 999px;
    background: none; font: 14.5px var(--mono);
  }

  /* Route slide: the step list, in two columns. */
  section.route ol {
    columns: 2; column-gap: 56px; max-width: none;
    margin: 22px 0 0; padding-left: 1.7em; font-size: 21px; line-height: 1.35;
  }
  section.route li { margin: 0 0 14px; padding-left: 4px; break-inside: avoid; }
  section.route li::marker { color: var(--accent); font-weight: 650; font-variant-numeric: tabular-nums; }
  section.route li a { color: var(--ink); font-weight: 600; text-decoration: none; }
  section.route li code {
    display: block; margin-top: 2px; padding: 0;
    background: none; color: var(--muted); font: 14px/1.4 var(--mono);
  }
---

<!-- _class: lead -->

<!-- _paginate: skip -->

<!-- _footer: "" -->

Waystation flow

# How way export renders a flow

From CLI flag to rendered text: the path a flow takes through `way export`.

`aaronmyatt/waystation-cli` · `main` · `68a2e62` · 9 steps · 6 files

---

<!-- _class: route -->

<!-- _paginate: skip -->

## Route

1. [CLI dispatch](#3) `src/cli.ts:116-124`
2. [Command delegates to the pipeline](#4) `src/commands/export.ts:39`
3. [Three composable stages](#5) `src/pipelines/exportMarkdown.ts:46-49`
4. [One row per step](#6) `src/pipelines/buildFlowAggregate.ts:100`
5. [Rows become a FlowAggregate](#7) `src/pipelines/buildFlowAggregate.ts:126-141`
6. [The renderer is a pure function](#8) `src/flows/markdown.ts:75`
7. [Code context becomes a fenced block](#9) `src/flows/markdown.ts:145-152`
8. [Terminal pretty-print](#10) `src/flows/renderTerminal.ts:43`
9. [Where a new format plugs in](#11)

---

<!-- _header: "[`src/cli.ts:116-124`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/cli.ts#L116-L124)" -->

## CLI dispatch

The `export` case forwards parsed flags to `exportCommand`. No domain logic lives here.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "116\A 117\A 118\A 119\A 120\A 121\A 122\A 123\A 124"; --hit: -1; }</style>

```typescript
      case 'export':
        await exportCommand(rest[0], {
          ...common,
          out: args.out,
          frontmatter: args.frontmatter,
          exportLinks: args['export-links'],
          pretty: args.pretty,
        });
        break;
```

---

<!-- _header: "[`src/commands/export.ts:39`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/commands/export.ts#L39)" -->

## Command delegates to the pipeline

Thin command, fat pipeline. The command only resolves the flow id and picks **render options**.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "36\A 37\A 38\A 39\A 40\A 41\A 42"; --hit: 3; }</style>

```typescript
  // that `way show` uses, so `way export "TASK-161"` works identically.
  flowId = await resolveFlowId(flowId);

  const { markdown } = await exportMarkdown.process({
    flowId,
    frontmatter: opts.frontmatter ?? false,
    render: {
```

---

<!-- _header: "[`src/pipelines/exportMarkdown.ts:46-49`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/pipelines/exportMarkdown.ts#L46-L49)" -->

## Three composable stages

Each stage takes the context and returns it enriched:

- `loadAggregate` reads the flow from SQLite
- `renderMarkdownBody` turns it into text
- `maybeApplyFrontmatter` prepends the JSON blob

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "46\A 47\A 48\A 49"; --hit: -1; }</style>

```typescript
export const exportMarkdown: Pipeline<ExportCtx> = new Pipeline<ExportCtx>()
  .pipe(loadAggregate)
  .pipe(renderMarkdownBody)
  .pipe(maybeApplyFrontmatter);
```

---

<!-- _header: "[`src/pipelines/buildFlowAggregate.ts:100`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/pipelines/buildFlowAggregate.ts#L100)" -->

## One row per step

The canonical query. Steps come back ordered by `order_index`, with match and note data nested as JSON.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "97\A 98\A 99\A 100\A 101\A 102\A 103"; --hit: 3; }</style>

```typescript
     LEFT JOIN matches m ON m.id = fm.matches_id
     LEFT JOIN step_contents sc ON sc.id = fm.content_id
     WHERE fm.flows_id = ? AND fm.archived = 0
     ORDER BY fm.order_index ASC`,
    [ctx.flowId],
  );
  return { ...ctx, rawMatches: rows };
```

---

<!-- _header: "[`src/pipelines/buildFlowAggregate.ts:126-141`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/pipelines/buildFlowAggregate.ts#L126-L141) · showing 14 of 16 lines" -->

## Rows become a FlowAggregate

Nested JSON blobs are parsed, then appended through a JSON pointer. This object is the *format-neutral* input every renderer reads.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "126\A 127\A 128\A 129\A 130\A 131\A 132\A 133\A 134\A 135\A 136\A 137\A 138\A 139"; --hit: -1; }</style>

```typescript
  for (const row of ctx.rawMatches ?? []) {
    const match = row.match ? JSON.parse(row.match) : undefined;
    const step_content = row.step_content ? JSON.parse(row.step_content) : undefined;
    const state: FlowMatchState = {
      flow_match_id: row.flow_match_id,
      flows_id: row.flows_id,
      matches_id: row.matches_id ?? undefined,
      order_index: row.order_index,
      content_kind: row.content_kind,
      content_id: row.content_id,
      updated_at: row.flow_match_updated_at,
      match,
      step_content,
    };
```

---

<!-- _header: "[`src/flows/markdown.ts:75`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/flows/markdown.ts#L75)" -->

## The renderer is a pure function

Aggregate in, string out. A new format is a sibling of this function. See the [CommonMark spec](https://commonmark.org/) for the output target.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "72\A 73\A 74\A 75\A 76\A 77\A 78"; --hit: 3; }</style>

```typescript
 * Render the flow aggregate body as Markdown. Does *not* include
 * frontmatter — call {@linkcode addFrontmatter} separately if you want it.
 */
export function generateFlowMarkdown(
  aggregate: FlowAggregate,
  opts: RenderOptions = {},
): string {
```

---

<!-- _header: "[`src/flows/markdown.ts:145-152`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/flows/markdown.ts#L145-L152)" -->

## Code context becomes a fenced block

Line numbers are baked into the text here, so the fence language hint is all a viewer gets for colour.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "145\A 146\A 147\A 148\A 149\A 150\A 151\A 152"; --hit: -1; }</style>

````typescript
        const lang = (grepMeta as { language?: string }).language || 'text';
        md += '\n```' + lang + '\n';
        ctxLines.forEach((ln: string, idx: number) => {
          const ln_no = startLine + idx;
          const safeLine = String(ln || '').replace(/\r?\n$/, '');
          md += `   ${ln_no}: ${safeLine}\n`;
        });
        md += '```\n';
````

---

<!-- _header: "[`src/flows/renderTerminal.ts:43`](https://github.com/aaronmyatt/waystation-cli/blob/68a2e62b7694de882c747af1372af71f675364e9/src/flows/renderTerminal.ts#L43)" -->

## Terminal pretty-print

With `--pretty`, markdown goes through the glow / bat / marked-terminal fallback chain.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "40\A 41\A 42\A 43\A 44\A 45\A 46"; --hit: 3; }</style>

```typescript
 *
 * Returns which renderer ended up being used; the caller usually ignores it.
 */
export async function prettyPrintMarkdown(
  md: string,
  config: RenderConfig = {},
): Promise<RenderOutcome> {
```

---

## Where a new format plugs in

A note-only step: no file behind it.

1. Add a sibling renderer next to `generateFlowMarkdown`
2. Pick it in the render stage
3. Leave the aggregate query alone
