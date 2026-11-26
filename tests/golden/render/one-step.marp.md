---
marp: true
theme: default
size: 16:9
paginate: true
title: "One"
footer: "One"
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

# One

1 step · 1 file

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
