#!/usr/bin/env node
// Generates shared evaluation vectors: project + sample times -> expected values,
// computed by reference/evaluate.mjs. Native engines (C++, Dart) must reproduce
// them within 1e-6. Usage: node tools/gen-vectors.mjs
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { evaluateComposition, TICKS_PER_SECOND as S } from '../reference/evaluate.mjs';
import { validateProject } from '../validate.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'vectors');
mkdirSync(outDir, { recursive: true });

// --- deterministic PRNG (mulberry32) ----------------------------------------
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
let idSeq = 1;
/** Deterministic ULID-shaped id: "01JF" + counter in Crockford base32. */
const ulid = () => {
  let n = idSeq++;
  let s = '';
  for (let i = 0; i < 22; i++) {
    s = CROCKFORD[n % 32] + s;
    n = Math.floor(n / 32);
  }
  return `01JF${s}`;
};

function randomProject(seed) {
  const r = rng(seed);
  const pick = (arr) => arr[Math.floor(r() * arr.length)];
  const range = (a, b) => a + (b - a) * r();
  const int = (a, b) => Math.floor(range(a, b + 1));
  // Mix of frame-aligned and arbitrary tick values, plus very large ones.
  const tick = (maxSec) =>
    r() < 0.1 ? int(0, 1e13) : r() < 0.5 ? int(0, maxSec * 30) * (S / 30) : int(0, maxSec * S);

  const ease = () =>
    r() < 0.3
      ? [range(0, 1), range(-0.5, 1.5), range(0, 1), range(-0.5, 1.5)] // overshoot
      : [range(0, 1), range(0, 1), range(0, 1), range(0, 1)];

  const keys = (n, value, spanSec) => {
    const times = new Set();
    while (times.size < n) times.add(tick(spanSec));
    return [...times]
      .sort((a, b) => a - b)
      .map((t) => {
        const interp = pick(['hold', 'linear', 'bezier', 'bezier']);
        const k = { id: ulid(), t, v: value(), interp };
        if (interp === 'bezier') k.ease = ease();
        return k;
      });
  };
  const anim = (value, spanSec) =>
    r() < 0.35 ? { value: value() } : { keys: keys(int(1, 6), value, spanSec) };

  const vec = (a, b) => () => [range(a, b), range(a, b)];
  const scalar = (a, b) => () => range(a, b);
  const color = () => () => [r(), r(), r(), range(0.2, 1)];

  const makeLayers = (depth, count) => {
    const layers = [];
    for (let i = 0; i < count; i++) {
      const kind = depth < 2 && r() < 0.25 ? 'group' : pick(['shape', 'text', 'solid', 'shape']);
      const inT = int(0, 3 * 30) * (S / 30);
      const layer = {
        id: ulid(),
        kind,
        name: `${kind} ${depth}.${i}`,
        visible: r() > 0.1,
        locked: false,
        time: { offset: int(-2 * 30, 4 * 30) * (S / 30), in: inT, out: inT + int(1, 8 * 30) * (S / 30) },
        transform: {
          anchor: anim(vec(-50, 50), 6),
          position: anim(vec(-200, 1300), 6),
          scale: anim(vec(-1.5, 3), 6),
          rotation: anim(scalar(-720, 720), 6),
          opacity: anim(scalar(0, 1), 6),
        },
      };
      if (r() < 0.25) layer.transform.skew = anim(scalar(-40, 40), 6);
      if (r() < 0.25) layer.transform.skewAxis = anim(scalar(-90, 90), 6);
      // Parent among earlier siblings keeps the graph acyclic.
      if (i > 0 && r() < 0.4) layer.parentId = layers[int(0, i - 1)].id;
      if (kind === 'group') layer.layers = makeLayers(depth + 1, int(1, 4));
      if (kind === 'shape') layer.shape = { geometry: { type: 'ellipse', size: { value: [200, 200] } } };
      if (kind === 'text') {
        layer.text = {
          content: { value: 'Тест' },
          font: { family: 'Inter', weight: 700, italic: false },
          size: { value: 80 },
          color: anim(color(), 6),
          align: 'center',
        };
      }
      if (kind === 'solid') Object.assign(layer, { color: anim(color(), 6), width: 1080, height: 1920 });
      layers.push(layer);
    }
    return layers;
  };

  return {
    format: 'evolion.project',
    schemaVersion: 1,
    id: ulid(),
    meta: { name: `random ${seed}`, createdAt: '2026-11-29T00:00:00Z', modifiedAt: '2026-11-29T00:00:00Z', appVersion: 'gen' },
    settings: { colorSpace: 'srgb', audioSampleRate: 48000, previewQuality: 'auto' },
    assets: [],
    mainCompositionId: '01JF0000000000000000000ZZZ',
    compositions: [
      {
        id: '01JF0000000000000000000ZZZ',
        name: 'Main',
        width: 1080,
        height: 1920,
        frameRate: { num: 30, den: 1 },
        duration: 10 * S,
        background: [0, 0, 0, 1],
        markers: [],
        layers: makeLayers(0, int(4, 10)),
      },
    ],
  };
}

/** Sample times: random, every key time (projected to composition time) and range edges. */
function sampleTimes(project, seed, count) {
  const r = rng(seed ^ 0xabcdef);
  const times = new Set([0, 1]);
  for (let i = 0; i < count; i++) times.add(Math.floor(r() * 12 * S) - S);
  const walk = (layers, base) => {
    for (const l of layers) {
      const off = base + l.time.offset;
      times.add(off + l.time.in);
      times.add(off + l.time.out);
      times.add(off + l.time.out - 1);
      for (const p of Object.values(l.transform)) for (const k of p.keys ?? []) times.add(off + k.t);
      if (l.layers) walk(l.layers, off);
    }
  };
  walk(project.compositions[0].layers, 0);
  let all = [...times].filter((t) => Math.abs(t) <= Number.MAX_SAFE_INTEGER);
  // Keep files small: a deterministic subset of at most `limit` times.
  const limit = 100;
  if (all.length > limit) {
    for (let i = all.length - 1; i > 0; i--) {
      const j = Math.floor(r() * (i + 1));
      [all[i], all[j]] = [all[j], all[i]];
    }
    all = all.slice(0, limit);
  }
  return all.sort((a, b) => a - b);
}

function vectorFile(name, project, times) {
  const { errors } = validateProject(project);
  if (errors.length) throw new Error(`${name}: generated project is invalid:\n${errors.join('\n')}`);
  const comp = project.compositions[0];
  const samples = times.map((t) => ({
    t,
    layers: Object.fromEntries(evaluateComposition(comp, t)),
  }));
  writeFileSync(join(outDir, `${name}.json`), JSON.stringify({ name, project, samples }));
  console.log(`${name}: ${samples.length} samples`);
}

const trailer = JSON.parse(readFileSync(join(root, 'examples/trailer.evproj/project.json'), 'utf8'));
vectorFile('trailer', trailer, sampleTimes(trailer, 1, 120));
for (const seed of [1, 2, 3, 4, 5, 6, 7, 8]) {
  const p = randomProject(seed);
  vectorFile(`random-${seed}`, p, sampleTimes(p, seed, 60));
}
