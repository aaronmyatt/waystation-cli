// ──────────────────────────────────────────────────────────────────────────
// Record what the TypeScript renderers print, before they go.
//
// For each input below this writes, into tests/golden/render/:
//
//   <input>.aggregate.json   the stored rows fed in (`way show --json`)
//   <input>.view.json        the view built from them (`way export --json`)
//   <input>.<format>         each renderer's output, plain and with options
//
// tests/render.test.coffee holds the CoffeeScript renderers to these files.
// Throwaway: this script is deleted with the TypeScript it records from.
//
//   deno run --allow-read --allow-write scripts/record-render-goldens.ts
//
// References:
//   • Deno.writeTextFileSync:  https://docs.deno.com/api/deno/~/Deno.writeTextFileSync
//   • Dynamic import():        https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Operators/import
//   • data: URLs:              https://developer.mozilla.org/en-US/docs/Web/URI/Reference/Schemes/data
// ──────────────────────────────────────────────────────────────────────────

import fixture from './render/fixtures/flow.json' with { type: 'json' };
import { normalize } from './render/_shared.ts';
import type { FlowInput } from './render/_shared.ts';
import { renderCodeTour } from './render/codetour.ts';
import { renderHtml } from './render/html.ts';
import { renderMarp } from './render/marp.ts';
import { renderMermaid } from './render/mermaid.ts';
import { renderTypstData } from './render/typst.ts';

const OUT = new URL('../tests/golden/render/', import.meta.url);

/**
 * A flow that a Deno test file defines but does not export. Copying it here
 * could drift from the test, so the part of the file from `from` up to `to`
 * is run as a module of its own. Deno strips the types of a data: URL import.
 */
async function lift(file: string, from: string, to: string, name: string): Promise<FlowInput> {
  const text = await Deno.readTextFile(new URL(`../tests/${file}`, import.meta.url));
  const [start, end] = [text.indexOf(from), text.indexOf(to)];
  if (start < 0 || end < start) throw new Error(`${file}: cannot find "${from}" … "${to}"`);
  const source = `type FlowInput = any;\n${text.slice(start, end)}\nexport default ${name};`;
  return (await import(`data:application/typescript,${encodeURIComponent(source)}`)).default;
}

const INPUTS: Record<string, FlowInput> = {
  // A real flow captured from this repo, plus one note-only step.
  fixture: fixture as FlowInput,
  // Every stored shape, every note construct, and the slide-fitting cases.
  tricky: await lift('render_coffee.test.ts', '/** A code match', 'const INPUTS', 'tricky'),
  // Every text field tries to break out of its container.
  hostile: await lift('render_scripts.test.ts', 'const hostile', '// ── normalize', 'hostile'),
  empty: {},
  'one-step': { flow: { name: 'One' }, matches: fixture.matches.slice(0, 1) } as FlowInput,
};

const json = (value: unknown): string => JSON.stringify(value, null, 2) + '\n';

Deno.mkdirSync(OUT, { recursive: true });
for (const [name, input] of Object.entries(INPUTS)) {
  const files: Record<string, string> = {
    'aggregate.json': json(input),
    'view.json': json(normalize(input)),
    'html': renderHtml(input),
    'letter-plain.html': renderHtml(input, { paper: 'Letter', highlight: false }),
    'marp.md': renderMarp(input),
    'gaia-6.marp.md': renderMarp(input, { maxLines: 6, theme: 'gaia' }),
    'mmd': renderMermaid(input),
    'lr-fenced.mmd': renderMermaid(input, { direction: 'LR', links: false, fenced: true }),
    'tour': renderCodeTour(input),
    'noref.tour': renderCodeTour(input, { pinRef: false }),
    'typst.json': renderTypstData(input),
  };
  for (const [suffix, text] of Object.entries(files)) {
    Deno.writeTextFileSync(new URL(`${name}.${suffix}`, OUT), text);
  }
  console.log(`recorded ${name}: ${Object.keys(files).length} files`);
}
