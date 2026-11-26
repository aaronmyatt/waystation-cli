---
marp: true
theme: default
size: 16:9
paginate: true
title: "Tricky <b> \"flow\" \\ </style> --> name"
footer: "Tricky &lt;b> \"flow\" \\ &lt;/style> --> name"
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

# Tricky &lt;b> "flow" \ &lt;/style> --> name

With `code`, **bold**, *em*, a [link](https://example.com) and &lt;i>.

`/not/a/slug` · `feature/x` · 19 steps · 13 files

---

<!-- _class: route -->

<!-- _paginate: skip -->

## Route (1 of 2)

1. [C family: comments, strings, calls, types](#4) `src/a.ts:13`
2. [Python](#5) `tools/x.py:8`
3. [SQL is case-blind](#6) `db/q.sql:1`
4. [app.yaml:4](#7) `conf/app.yaml:4`
5. [run:1](#8) `bin/run:1`
6. [x.rb:1](#9) `lib/x.rb:1`
7. [Legacy context shape](#10) `/w/old.go:20`
8. [Broken grep_meta falls back to the line](#11) `src/b.ts:5-6`
9. [No context at all](#12) `src/c.unknownlang:1`
10. [Focal index out of range](#13) `src/d.ts:1`
11. [Every note construct &lt;b> \[x\] `c<d>`](#14)
12. [Range capture, longer than a slide](#15) `src/e.ts:100-139`
13. [Trimmed around the focal line](#16) `src/e.ts:231`
14. [A note too long to share a slide with its code](#17) `src/f.ts:5`

---

<!-- _class: route -->

<!-- _paginate: skip -->

## Route (2 of 2)

15. [Code that contains a fence](#19) `src/g.ts:1`
16. [Filler 0](#20)
17. [Filler 1](#21)
18. [Filler 2](#22)
19. [Filler 3](#23)

---

<!-- _header: "[`src/a.ts:13`](https://github.com/acme/demo/blob/abc1234def5678/src/a.ts#L13)" -->

## C family: comments, strings, calls, types

Short.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "10\A 11\A 12\A 13\A 14\A 15\A 16"; --hit: 3; }</style>

```typescript
/** JSDoc opener
 * body line
 */
export async function load(id: string): Promise<Flow> {
  const s = 'it\'s' + "q\"q" + `t${id}`; /* open
  still comment */ return new Map<string, Flow>().get(id) ?? 42_000.5;
}
```

---

<!-- _header: "[`tools/x.py:8`](https://github.com/acme/demo/blob/abc1234def5678/tools/x.py#L8)" -->

## Python

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "7\A 8\A 9"; --hit: 1; }</style>

```python
def f(x):
    return None  # done
    s = 'a'
```

---

<!-- _header: "[`db/q.sql:1`](https://github.com/acme/demo/blob/abc1234def5678/db/q.sql#L1)" -->

## SQL is case-blind

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1\A 2"; --hit: 0; }</style>

```sql
SELECT a, count(*) FROM t -- why
WHERE b = 'x' LIMIT 10
```

---

<!-- _header: "[`conf/app.yaml:4`](https://github.com/acme/demo/blob/abc1234def5678/conf/app.yaml#L4)" -->

## app.yaml:4

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "3\A 4"; --hit: 1; }</style>

```yaml
key: true # note
n: 12
```

---

<!-- _header: "[`bin/run:1`](https://github.com/acme/demo/blob/abc1234def5678/bin/run#L1)" -->

## run:1

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1"; --hit: 0; }</style>

```bash
if [ -f "$1" ]; then echo hi; fi # ok
```

---

<!-- _header: "[`lib/x.rb:1`](https://github.com/acme/demo/blob/abc1234def5678/lib/x.rb#L1)" -->

## x.rb:1

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1"; --hit: 0; }</style>

```ruby
def go; nil unless Thing.new(1); end # ok
```

---

<!-- _header: "`/w/old.go:20`" -->

## Legacy context shape

Old rows.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "18\A 19\A 20\A 21"; --hit: 2; }</style>

```go
a
b
x := 1
c
```

---

<!-- _header: "`src/b.ts:5-6`" -->

## Broken grep_meta falls back to the line

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "5\A 6"; --hit: -1; }</style>

```text
one
two
```

---

<!-- _header: "`src/c.unknownlang:1`" -->

## No context at all

---

<!-- _header: "[`src/d.ts:1`](https://github.com/acme/demo/blob/abc1234def5678/src/d.ts#L1)" -->

## Focal index out of range

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1\A 2"; --hit: -1; }</style>

```typescript
a
b
```

---

## Every note construct &lt;b> [x] `c<d>`

Para one **bold** *em* `code<x>` [ok](https://a.example/x?y=1&z=2) [bad](javascript:alert(1))
continues here snake_case_name.

- item one
* item `two`

1. first
2) second
***
```sh
echo "<b>" && echo ```
```

After &lt;!-- _class: x --> and &lt;style>p{}&lt;/style>.

---

<!-- _header: "[`src/e.ts:100-139`](https://github.com/acme/demo/blob/abc1234def5678/src/e.ts#L100-L139) · showing 14 of 40 lines" -->

## Range capture, longer than a slide

A range.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "100\A 101\A 102\A 103\A 104\A 105\A 106\A 107\A 108\A 109\A 110\A 111\A 112\A 113"; --hit: -1; }</style>

```typescript
const v0 = call(0); // line 0
const v1 = call(1); // line 1
const v2 = call(2); // line 2
const v3 = call(3); // line 3
const v4 = call(4); // line 4
const v5 = call(5); // line 5
const v6 = call(6); // line 6
const v7 = call(7); // line 7
const v8 = call(8); // line 8
const v9 = call(9); // line 9
const v10 = call(10); // line 10
const v11 = call(11); // line 11
const v12 = call(12); // line 12
const v13 = call(13); // line 13
```

---

<!-- _header: "[`src/e.ts:231`](https://github.com/acme/demo/blob/abc1234def5678/src/e.ts#L231) · showing 14 of 40 lines" -->

## Trimmed around the focal line

Trim.

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "224\A 225\A 226\A 227\A 228\A 229\A 230\A 231\A 232\A 233\A 234\A 235\A 236\A 237"; --hit: 7; }</style>

```typescript
const v24 = call(24); // line 24
const v25 = call(25); // line 25
const v26 = call(26); // line 26
const v27 = call(27); // line 27
const v28 = call(28); // line 28
const v29 = call(29); // line 29
const v30 = call(30); // line 30
const v31 = call(31); // line 31
const v32 = call(32); // line 32
const v33 = call(33); // line 33
const v34 = call(34); // line 34
const v35 = call(35); // line 35
const v36 = call(36); // line 36
const v37 = call(37); // line 37
```

---

<!-- _header: "[`src/f.ts:5`](https://github.com/acme/demo/blob/abc1234def5678/src/f.ts#L5)" -->

## A note too long to share a slide with its code

Line 0 word word word word word word word word word word word word word word 

Line 1 word word word word word word word word word word word word word word 

Line 2 word word word word word word word word word word word word word word 

Line 3 word word word word word word word word word word word word word word 

Line 4 word word word word word word word word word word word word word word 

Line 5 word word word word word word word word word word word word word word 

Line 6 word word word word word word word word word word word word word word 

Line 7 word word word word word word word word word word word word word word 

Line 8 word word word word word word word word word word word word word word 

Line 9 word word word word word word word word word word word word word word 

Line 10 word word word word word word word word word word word word word word 

Line 11 word word word word word word word word word word word word word word 

Line 12 word word word word word word word word word word word word word word 

Line 13 word word word word word word word word word word word word word word 

Line 14 word word word word word word word word word word word word word word 

Line 15 word word word word word word word word word word word word word word

---

<!-- _paginate: hold -->

<!-- _header: "[`src/f.ts:5`](https://github.com/acme/demo/blob/abc1234def5678/src/f.ts#L5)" -->

## A note too long to share a slide with its code

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1\A 2\A 3\A 4\A 5\A 6\A 7\A 8\A 9\A 10\A 11\A 12"; --hit: 4; }</style>

```typescript
const v0 = call(0); // line 0
const v1 = call(1); // line 1
const v2 = call(2); // line 2
const v3 = call(3); // line 3
const v4 = call(4); // line 4
const v5 = call(5); // line 5
const v6 = call(6); // line 6
const v7 = call(7); // line 7
const v8 = call(8); // line 8
const v9 = call(9); // line 9
const v10 = call(10); // line 10
const v11 = call(11); // line 11
```

---

<!-- _header: "[`src/g.ts:1`](https://github.com/acme/demo/blob/abc1234def5678/src/g.ts#L1)" -->

## Code that contains a fence

<style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "1\A 2"; --hit: 0; }</style>

`````typescript
md += '```' + lang;
md += '````';
`````

---

## Filler 0

Note.

---

## Filler 1

Note.

---

## Filler 2

Note.

---

## Filler 3

Note.
