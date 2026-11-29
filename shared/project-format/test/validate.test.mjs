import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { validateProject, TICKS_PER_SECOND } from '../validate.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const example = () =>
  JSON.parse(readFileSync(join(here, '../examples/trailer.evproj/project.json'), 'utf8'));

const comp = (p) => p.compositions[0];
const layer = (p, name) => {
  const find = (layers) => {
    for (const l of layers) {
      if (l.name === name) return l;
      if (l.layers) {
        const r = find(l.layers);
        if (r) return r;
      }
    }
  };
  return find(comp(p).layers);
};

const expectError = (p, fragment) => {
  const { errors } = validateProject(p);
  assert.ok(
    errors.some((e) => e.includes(fragment)),
    `expected error containing "${fragment}", got:\n${errors.join('\n') || '(none)'}`,
  );
};

test('example project is valid', () => {
  const { errors } = validateProject(example());
  assert.deepEqual(errors, []);
});

test('flicks divide common frame and sample durations exactly', () => {
  const rates = [[24, 1], [25, 1], [30, 1], [50, 1], [60, 1], [120, 1], [24000, 1001], [30000, 1001], [60000, 1001]];
  for (const [num, den] of rates) {
    assert.equal((TICKS_PER_SECOND * den) % num, 0, `${num}/${den}`);
  }
  for (const sr of [44100, 48000, 96000]) assert.equal(TICKS_PER_SECOND % sr, 0, `${sr}`);
});

test('rejects fractional time', () => {
  const p = example();
  layer(p, 'Круг').time.offset = 12.5;
  expectError(p, 'schema');
});

test('rejects in >= out', () => {
  const p = example();
  const l = layer(p, 'Круг');
  l.time.in = l.time.out;
  expectError(p, 'time.in must be < time.out');
});

test('rejects duplicate ids', () => {
  const p = example();
  layer(p, 'Круг').id = layer(p, 'Музыка').id;
  expectError(p, 'duplicate id');
});

test('rejects unknown asset reference', () => {
  const p = example();
  layer(p, 'Поток.mp4').source.assetId = '01JE0EVQ0000000000000000ZZ';
  expectError(p, 'not found');
});

test('rejects wrong asset kind for layer', () => {
  const p = example();
  layer(p, 'Поток.mp4').source.assetId = '01JE0EVQ000000000000000011'; // audio asset
  expectError(p, 'video layer cannot use audio asset');
});

test('rejects parent outside the same group', () => {
  const p = example();
  layer(p, 'Круг').parentId = layer(p, 'Заголовок').id; // title lives inside the group
  expectError(p, 'same composition or group');
});

test('rejects parenting cycles', () => {
  const p = example();
  layer(p, 'Заголовок').parentId = layer(p, 'Подзаголовок').id; // subtitle already -> title
  expectError(p, 'parenting cycle');
});

test('rejects unsorted keyframes', () => {
  const p = example();
  const keys = layer(p, 'Круг').transform.position.keys;
  keys[1].t = keys[0].t;
  expectError(p, 'strictly increasing');
});

test('rejects bezier key without ease', () => {
  const p = example();
  delete layer(p, 'Круг').transform.position.keys[0].ease;
  expectError(p, 'schema');
});

test('rejects ease x outside 0..1 but allows y overshoot', () => {
  const p = example();
  const k = layer(p, 'Круг').transform.position.keys[0];
  k.ease = [0.2, 1.8, 0.4, -0.3];
  assert.deepEqual(validateProject(p).errors, []);
  k.ease = [1.4, 0, 0.4, 1];
  expectError(p, 'schema');
});

test('rejects wrong value type in keyframe', () => {
  const p = example();
  layer(p, 'Заголовок').transform.opacity.keys[0].v = 'visible';
  expectError(p, 'schema');
});

test('rejects source on a text layer and children on a shape', () => {
  const p = example();
  layer(p, 'Заголовок').source = { assetId: '01JE0EVQ000000000000000010' };
  expectError(p, 'schema');
  const q = example();
  layer(q, 'Круг').layers = [];
  expectError(q, 'schema');
});

test('compositing: optional, gamma or linear only (ADR-0007)', () => {
  const p = example();
  delete p.settings.compositing;
  assert.deepEqual(validateProject(p).errors, []); // default = gamma (Alight Motion-like)
  for (const mode of ['gamma', 'linear']) {
    p.settings.compositing = mode;
    assert.deepEqual(validateProject(p).errors, []);
  }
  p.settings.compositing = 'log';
  expectError(p, 'schema');
});

test('rejects missing main composition', () => {
  const p = example();
  p.mainCompositionId = '01JE0EVQ0000000000000000ZZ';
  expectError(p, 'mainCompositionId');
});
